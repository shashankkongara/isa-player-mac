//
//  ISAAssistantVoice.swift
//  ISA Player
//
//  Voice for the assistant (Beta): the microphone is turned into text on this Mac with Apple's
//  speech recognition (SpeechAnalyzer + SpeechTranscriber, the same engine the Japanese subtitles
//  use), shown live as it is spoken; answers to spoken questions are read out with the best English
//  system voice installed, sentence by sentence while the answer streams in.
//
//  Audio never leaves the Mac. Nothing here touches the player's own audio.
//

import AVFoundation
import Speech

// MARK: - Listening

enum ISAVoiceError: LocalizedError {
  case micDenied, unavailable(String), failed(String)
  var errorDescription: String? {
    switch self {
    case .micDenied: return "Microphone access is off. Allow ISA Player Beta in System Settings › Privacy & Security › Microphone."
    case .unavailable(let why): return why
    case .failed(let why): return "Voice input stopped: \(why)"
    }
  }
}

/// One listening session at a time. Callbacks arrive on the main thread.
final class ISAAssistantListener {
  /// Live transcript (finished words + the words still being recognised).
  var onText: ((String) -> Void)?
  /// Microphone level, 0…1, about 20 times a second.
  var onLevel: ((Float) -> Void)?
  /// A short silence after speech (click-to-talk sends then).
  var onSilence: (() -> Void)?
  var onError: ((Error) -> Void)?

  private(set) var isListening = false
  private var engine: AVAudioEngine?
  private var session: AnyObject?   // ISASpeechSession on macOS 26+
  private var finalText = ""
  private var volatileText = ""
  private var heardSpeech = false
  private var lastVoice = CACurrentMediaTime()
  private var lastLevelSent = 0.0

  var transcript: String { (finalText + " " + volatileText).trimmingCharacters(in: .whitespacesAndNewlines) }

  static func checkMicrophone(_ done: @escaping (Bool) -> Void) {
    switch AVCaptureDevice.authorizationStatus(for: .audio) {
    case .authorized: done(true)
    case .notDetermined: AVCaptureDevice.requestAccess(for: .audio) { ok in DispatchQueue.main.async { done(ok) } }
    default: done(false)
    }
  }

  func start() {
    guard !isListening else { return }
    finalText = ""; volatileText = ""; heardSpeech = false
    lastVoice = CACurrentMediaTime()
    guard #available(macOS 26.0, *) else {
      onError?(ISAVoiceError.unavailable("Voice input needs macOS 26 or later."))
      return
    }
    isListening = true
    ISAAssistantListener.checkMicrophone { [weak self] ok in
      guard let self, self.isListening else { return }
      guard ok else { self.isListening = false; self.onError?(ISAVoiceError.micDenied); return }
      Task { @MainActor in
        do { try await self.begin() } catch {
          self.isListening = false
          self.teardown()
          self.onError?(error)
        }
      }
    }
  }

  @available(macOS 26.0, *)
  @MainActor private func begin() async throws {
    let speech = try await ISASpeechSession.make()
    guard isListening else { return }
    session = speech
    speech.onResult = { [weak self] text, isFinal in
      DispatchQueue.main.async {
        guard let self, self.isListening else { return }
        if isFinal { self.finalText += (self.finalText.isEmpty ? "" : " ") + text; self.volatileText = "" }
        else { self.volatileText = text }
        self.onText?(self.transcript)
      }
    }
    let engine = AVAudioEngine()
    let input = engine.inputNode
    let format = input.outputFormat(forBus: 0)
    guard format.sampleRate > 0 else { throw ISAVoiceError.unavailable("No microphone found.") }
    input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self, weak speech] buffer, _ in
      speech?.feed(buffer)
      guard let data = buffer.floatChannelData?[0] else { return }
      var sum: Float = 0
      let n = Int(buffer.frameLength)
      for i in 0..<n { sum += data[i] * data[i] }
      let rms = n > 0 ? sqrt(sum / Float(n)) : 0
      // Roughly −50 dB → 0, −10 dB → 1.
      let level = max(0, min(1, (20 * log10(max(rms, 1e-6)) + 50) / 40))
      DispatchQueue.main.async { self?.level(level) }
    }
    engine.prepare()
    try engine.start()
    self.engine = engine
  }

  private func level(_ value: Float) {
    guard isListening else { return }
    let now = CACurrentMediaTime()
    if value > 0.35 { lastVoice = now; heardSpeech = true }
    if now - lastLevelSent > 0.045 { lastLevelSent = now; onLevel?(value) }
    // 1.4 s of quiet after something was said (and some text has arrived).
    if heardSpeech, now - lastVoice > 1.4, !transcript.isEmpty {
      heardSpeech = false
      onSilence?()
    }
  }

  /// Stops listening; `done` gets the final transcript (after the recogniser has finished).
  func stop(_ done: ((String) -> Void)? = nil) {
    guard isListening else { done?(transcript); return }
    isListening = false
    engine?.inputNode.removeTap(onBus: 0)
    engine?.stop()
    engine = nil
    guard #available(macOS 26.0, *), let speech = session as? ISASpeechSession else { done?(transcript); return }
    session = nil
    speech.onResult = { [weak self] text, isFinal in
      DispatchQueue.main.async {
        guard let self else { return }
        if isFinal { self.finalText += (self.finalText.isEmpty ? "" : " ") + text; self.volatileText = "" }
        else { self.volatileText = text }
      }
    }
    Task {
      await speech.finish()
      await MainActor.run { done?(self.transcript) }
    }
  }

  func cancel() {
    guard isListening else { return }
    isListening = false
    teardown()
  }

  private func teardown() {
    engine?.inputNode.removeTap(onBus: 0)
    engine?.stop()
    engine = nil
    if #available(macOS 26.0, *), let speech = session as? ISASpeechSession { Task { await speech.cancel() } }
    session = nil
  }
}

/// SpeechAnalyzer with an English transcriber that reports words as they are recognised.
@available(macOS 26.0, *)
final class ISASpeechSession: @unchecked Sendable {
  var onResult: ((String, Bool) -> Void)?
  private let analyzer: SpeechAnalyzer
  private let transcriber: SpeechTranscriber
  private let format: AVAudioFormat
  private var converter: AVAudioConverter?
  private var converterFrom: AVAudioFormat?
  private let continuation: AsyncStream<AnalyzerInput>.Continuation
  private var tasks: [Task<Void, Never>] = []
  private let lock = NSLock()

  private static var cachedLocale: Locale?

  static func make() async throws -> ISASpeechSession {
    let locale: Locale
    if let cachedLocale { locale = cachedLocale } else {
      var found = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-US"))
      if found == nil { found = await SpeechTranscriber.supportedLocale(equivalentTo: Locale.current) }
      guard let l = found else {
        throw ISAVoiceError.unavailable("English speech recognition isn't available on this Mac.")
      }
      locale = l
    }
    let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [.volatileResults],
                                        attributeOptions: [])
    if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
      try await request.downloadAndInstall()
    }
    cachedLocale = locale
    guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
      throw ISAVoiceError.unavailable("Speech recognition has no usable audio format.")
    }
    let session = ISASpeechSession(transcriber: transcriber, format: format)
    try await session.analyzer.prepareToAnalyze(in: format)
    session.run()
    return session
  }

  private init(transcriber: SpeechTranscriber, format: AVAudioFormat) {
    self.transcriber = transcriber
    self.format = format
    analyzer = SpeechAnalyzer(modules: [transcriber])
    var c: AsyncStream<AnalyzerInput>.Continuation!
    let stream = AsyncStream<AnalyzerInput> { c = $0 }
    continuation = c
    let analyzer = self.analyzer
    tasks.append(Task { try? await analyzer.start(inputSequence: stream) })
  }

  private func run() {
    let transcriber = self.transcriber
    tasks.append(Task { [weak self] in
      do {
        for try await result in transcriber.results {
          let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
          self?.onResult?(text, result.isFinal)
        }
      } catch {}
    })
  }

  /// Called on the audio thread with microphone buffers in the input's own format.
  func feed(_ buffer: AVAudioPCMBuffer) {
    lock.lock(); defer { lock.unlock() }
    let input = buffer.format
    if input == format { continuation.yield(AnalyzerInput(buffer: buffer)); return }
    if converter == nil || converterFrom != input {
      converter = AVAudioConverter(from: input, to: format)
      converterFrom = input
    }
    guard let converter else { return }
    let ratio = format.sampleRate / input.sampleRate
    guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64) else { return }
    var fed = false
    var error: NSError?
    converter.convert(to: out, error: &error) { _, status in
      if fed { status.pointee = .noDataNow; return nil }
      fed = true; status.pointee = .haveData; return buffer
    }
    if error == nil, out.frameLength > 0 { continuation.yield(AnalyzerInput(buffer: out)) }
  }

  func finish() async {
    continuation.finish()
    try? await analyzer.finalizeAndFinishThroughEndOfInput()
    // Let the last results arrive.
    try? await Task.sleep(nanoseconds: 150_000_000)
    tasks.forEach { $0.cancel() }
  }

  func cancel() async {
    continuation.finish()
    await analyzer.cancelAndFinishNow()
    tasks.forEach { $0.cancel() }
  }
}

// MARK: - Test hook

final class ISATextCollector: @unchecked Sendable {
  private let lock = NSLock()
  private var parts: [String] = []
  func append(_ s: String) { lock.lock(); parts.append(s); lock.unlock() }
  var text: String { lock.lock(); defer { lock.unlock() }; return parts.joined(separator: " ") }
}

enum ISAVoiceSelfTest {
  /// Runs speech recognition on an audio file (instead of the microphone) and writes the text and
  /// the time it took: `script-message isa-assistant transcribe <audio> <out>`.
  static func transcribe(_ audioPath: String, to out: String) {
    guard #available(macOS 26.0, *) else {
      try? "unavailable: needs macOS 26\n".write(toFile: out, atomically: true, encoding: .utf8); return
    }
    Task.detached {
      let t0 = CACurrentMediaTime()
      var text = ""
      var line = ""
      do {
        let session = try await ISASpeechSession.make()
        let tReady = CACurrentMediaTime()
        let collected = ISATextCollector()
        session.onResult = { t, isFinal in if isFinal { collected.append(t) } }
        let file = try AVAudioFile(forReading: URL(fileURLWithPath: audioPath))
        let format = file.processingFormat
        while file.framePosition < file.length {
          guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) else { break }
          try file.read(into: buf, frameCount: 4096)
          if buf.frameLength == 0 { break }
          session.feed(buf)
        }
        await session.finish()
        text = collected.text
        line = String(format: "ready in %.0f ms, done in %.0f ms\n", (tReady - t0) * 1000, (CACurrentMediaTime() - t0) * 1000)
      } catch {
        line = "error: \(error.localizedDescription)\n"
      }
      try? (text + "\n" + line).write(toFile: out, atomically: true, encoding: .utf8)
    }
  }
}

// MARK: - Speaking

/// Reads answers aloud sentence by sentence as they stream in. Thread-safe `feed`/`finish`/`stop`.
final class ISAAssistantSpeaker: NSObject, AVSpeechSynthesizerDelegate {
  /// Speaking started or stopped (main thread).
  var onSpeaking: ((Bool) -> Void)?
  private let synth = AVSpeechSynthesizer()
  private var pending = ""
  private let lock = NSLock()
  private var queued = 0

  override init() {
    super.init()
    synth.delegate = self
  }

  static let voice: AVSpeechSynthesisVoice? = {
    func novelty(_ v: AVSpeechSynthesisVoice) -> Bool {
      if #available(macOS 14.0, *) { return v.voiceTraits.contains(.isNoveltyVoice) || v.voiceTraits.contains(.isPersonalVoice) }
      return false
    }
    let english = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") && !novelty($0) }
    func rank(_ v: AVSpeechSynthesisVoice) -> Int {
      var r = 0
      switch v.quality { case .premium: r += 300; case .enhanced: r += 200; default: break }
      if v.language == "en-US" { r += 20 } else if v.language == "en-GB" { r += 10 }
      return r
    }
    return english.max { rank($0) < rank($1) } ?? AVSpeechSynthesisVoice(language: "en-US")
  }()

  var isSpeaking: Bool { synth.isSpeaking }

  func feed(_ text: String) {
    lock.lock()
    pending += text
    var sentences: [String] = []
    // Speak whole sentences as soon as they are complete.
    while let r = pending.range(of: #"[.!?](\s|$)|\n"#, options: .regularExpression), r.upperBound < pending.endIndex || pending.hasSuffix("\n") {
      sentences.append(String(pending[..<r.upperBound]))
      pending = String(pending[r.upperBound...])
    }
    lock.unlock()
    sentences.forEach(speak)
  }

  func finish() {
    lock.lock()
    let rest = pending
    pending = ""
    lock.unlock()
    speak(rest)
  }

  func stop() {
    lock.lock(); pending = ""; lock.unlock()
    DispatchQueue.main.async {
      if self.synth.isSpeaking { self.synth.stopSpeaking(at: .immediate) }
    }
  }

  /// Markdown and links out, so only words are read.
  static func plain(_ s: String) -> String {
    var t = s
    t = t.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression)
    t = t.replacingOccurrences(of: #"[*_`#>]"#, with: "", options: .regularExpression)
    t = t.replacingOccurrences(of: #"^\s*[-•]\s+"#, with: "", options: [.regularExpression])
    return t.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private func speak(_ sentence: String) {
    let text = ISAAssistantSpeaker.plain(sentence)
    guard text.rangeOfCharacter(from: .alphanumerics) != nil else { return }
    DispatchQueue.main.async {
      let u = AVSpeechUtterance(string: text)
      u.voice = ISAAssistantSpeaker.voice
      u.rate = AVSpeechUtteranceDefaultSpeechRate * 1.04
      u.postUtteranceDelay = 0.05
      self.queued += 1
      if self.queued == 1 { self.onSpeaking?(true) }
      self.synth.speak(u)
    }
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { done() }
  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { done() }

  private func done() {
    DispatchQueue.main.async {
      self.queued = max(0, self.queued - 1)
      if self.queued == 0 { self.onSpeaking?(false) }
    }
  }
}
