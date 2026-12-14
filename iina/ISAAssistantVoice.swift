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
  case micDenied, speechDenied, noAudio, nothingHeard, unavailable(String), failed(String)
  var errorDescription: String? {
    switch self {
    case .micDenied: return "Isa can't use the microphone. Allow ISA Player Beta in Privacy & Security › Microphone."
    case .speechDenied: return "Speech recognition is off for ISA Player Beta in Privacy & Security › Speech Recognition."
    case .noAudio: return "No sound is coming from the microphone. Check the input device in Sound settings."
    case .nothingHeard: return "Didn't catch that. Click the mic and try again."
    case .unavailable(let why): return why
    case .failed(let why): return "Voice input stopped: \(why)"
    }
  }
  /// The System Settings page that fixes it, if any.
  var settingsURL: URL? {
    switch self {
    case .micDenied: return URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
    case .speechDenied: return URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_SpeechRecognition")
    case .noAudio: return URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension?input")
    default: return nil
    }
  }
}

/// Voice diagnostics (no words, only events and numbers) in /tmp/isa-voice.log.
func isaVoiceLog(_ message: String) {
  let line = ISAAssistant.timestamp() + " " + message + "\n"
  let url = URL(fileURLWithPath: "/tmp/isa-voice.log")
  if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
  else { try? line.write(to: url, atomically: true, encoding: .utf8) }
}

/// The microphone through an Audio Queue: input only. (AVAudioEngine joins the microphone and the
/// speakers into one aggregate device; the film's own audio output then changes its configuration
/// and the engine stops itself a moment after starting, so nothing was ever heard.)
final class ISAMicCapture {
  let format: AVAudioFormat
  private var queue: AudioQueueRef?
  private let onBuffer: (AVAudioPCMBuffer) -> Void
  private let dispatch = DispatchQueue(label: "com.isaplayer.mic", qos: .userInteractive)

  /// Mono 16-bit at 16 kHz is what speech recognition works in; the queue converts from the device.
  init(onBuffer: @escaping (AVAudioPCMBuffer) -> Void) {
    format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!
    self.onBuffer = onBuffer
  }

  func start() throws {
    var asbd = format.streamDescription.pointee
    var q: AudioQueueRef?
    let format = self.format
    let onBuffer = self.onBuffer
    let status = AudioQueueNewInputWithDispatchQueue(&q, &asbd, 0, dispatch) { queue, buffer, _, _, _ in
      let bytes = Int(buffer.pointee.mAudioDataByteSize)
      let frames = AVAudioFrameCount(bytes / 2)
      if frames > 0, let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) {
        pcm.frameLength = frames
        memcpy(pcm.int16ChannelData![0], buffer.pointee.mAudioData, bytes)
        onBuffer(pcm)
      }
      AudioQueueEnqueueBuffer(queue, buffer, 0, nil)
    }
    guard status == noErr, let q else { throw ISAVoiceError.failed("the microphone could not be opened (\(status))") }
    queue = q
    for _ in 0..<4 {  // 4 × 100 ms
      var buf: AudioQueueBufferRef?
      if AudioQueueAllocateBuffer(q, 3200, &buf) == noErr, let buf { AudioQueueEnqueueBuffer(q, buf, 0, nil) }
    }
    let started = AudioQueueStart(q, nil)
    guard started == noErr else {
      AudioQueueDispose(q, true); queue = nil
      throw ISAVoiceError.failed("the microphone did not start (\(started))")
    }
  }

  func stop() {
    guard let queue else { return }
    self.queue = nil
    AudioQueueStop(queue, true)
    AudioQueueDispose(queue, true)
  }

  /// 0…1: about −55 dB → 0, −15 dB → 1.
  static func level(_ buffer: AVAudioPCMBuffer) -> Float {
    guard let data = buffer.int16ChannelData?[0] else { return 0 }
    let n = Int(buffer.frameLength)
    guard n > 0 else { return 0 }
    var sum: Float = 0
    for i in 0..<n { let v = Float(data[i]) / 32768; sum += v * v }
    let rms = sqrt(sum / Float(n))
    return max(0, min(1, (20 * log10(max(rms, 1e-7)) + 55) / 40))
  }
}

/// One listening session at a time. Callbacks arrive on the main thread.
final class ISAAssistantListener {
  /// Live transcript (finished words + the words still being recognised).
  var onText: ((String) -> Void)?
  /// Microphone level, 0…1, about 20 times a second.
  var onLevel: ((Float) -> Void)?
  /// Speech then a short pause (click-to-talk sends then).
  var onSilence: (() -> Void)?
  var onError: ((ISAVoiceError) -> Void)?

  private(set) var isListening = false
  private var mic: ISAMicCapture?
  private var session: AnyObject?   // ISASpeechSession on macOS 26+
  private var pending: [AVAudioPCMBuffer] = []  // audio heard before recognition is ready
  private let lock = NSLock()
  private var finalText = ""
  private var volatileText = ""
  private var startedAt = CACurrentMediaTime()
  private var lastChange = CACurrentMediaTime()
  private var buffers = 0
  private var peak: Float = 0
  private var lastLevelSent = 0.0
  private var watchdog: Timer?
  private var generation = 0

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
    guard #available(macOS 26.0, *) else {
      onError?(.unavailable("Voice input needs macOS 26 or later.")); return
    }
    generation += 1
    let gen = generation
    finalText = ""; volatileText = ""; buffers = 0; peak = 0
    startedAt = CACurrentMediaTime(); lastChange = startedAt
    lock.lock(); pending = []; lock.unlock()
    isListening = true
    isaVoiceLog("start, mic permission \(AVCaptureDevice.authorizationStatus(for: .audio).rawValue)")
    let check: (@escaping (Bool) -> Void) -> Void = ISAAssistantListener.testFile != nil ? { $0(true) } : ISAAssistantListener.checkMicrophone
    check { [weak self] ok in
      guard let self, self.isListening, self.generation == gen else { return }
      guard ok else { self.fail(.micDenied); return }
      // The microphone first, so the first words are kept while recognition gets ready.
      if let file = ISAAssistantListener.testFile {
        // Test only: a recording played in real time in place of the microphone, in the
        // microphone's exact format, through the same handler.
        ISAAssistantListener.testFile = nil
        ISAAssistantListener.play(file) { [weak self] buffer in self?.heard(buffer) }
      } else {
        let mic = ISAMicCapture { [weak self] buffer in self?.heard(buffer) }
        do { try mic.start() } catch { self.fail(error as? ISAVoiceError ?? .failed("\(error)")); return }
        self.mic = mic
      }
      isaVoiceLog("mic started")
      self.watchdog = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.check() }
      Task { @MainActor in
        do {
          let speech = try await ISASpeechSession.make()
          guard self.isListening, self.generation == gen else { await speech.cancel(); return }
          speech.onResult = { [weak self] text, isFinal in
            DispatchQueue.main.async { self?.result(text, isFinal: isFinal, gen: gen) }
          }
          self.lock.lock()
          self.session = speech
          let early = self.pending
          self.pending = []
          self.lock.unlock()
          early.forEach { speech.feed($0) }
          isaVoiceLog("recognition ready after \(Int((CACurrentMediaTime() - self.startedAt) * 1000)) ms, \(early.count) early buffers")
        } catch {
          isaVoiceLog("recognition failed: \(error)")
          self.fail(.unavailable("Speech recognition isn't ready: \(error.localizedDescription)"))
        }
      }
    }
  }

  /// Test hook: the next `start()` listens to this file instead of the microphone.
  static var testFile: String?
  static var debugResults = false

  /// Plays a sound file as 0.1 s microphone buffers (16 kHz mono Int16), in real time, then 2 s of silence.
  static func play(_ path: String, to sink: @escaping (AVAudioPCMBuffer) -> Void) {
    DispatchQueue.global(qos: .userInitiated).async {
      guard let file = try? AVAudioFile(forReading: URL(fileURLWithPath: path)),
            let src = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
            (try? file.read(into: src)) != nil else { return }
      let fmt = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!
      guard let conv = AVAudioConverter(from: file.processingFormat, to: fmt) else { return }
      let outFrames = AVAudioFrameCount(Double(src.frameLength) * 16000 / file.processingFormat.sampleRate) + 1600
      guard let all = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: outFrames + 32000) else { return }
      var fed = false
      _ = conv.convert(to: all, error: nil) { _, status in
        if fed { status.pointee = .endOfStream; return nil }
        fed = true; status.pointee = .haveData; return src
      }
      let total = Int(all.frameLength) + 32000   // + 2 s of silence
      var at = 0
      while at < total {
        let n = min(1600, total - at)
        guard let chunk = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: 1600) else { return }
        chunk.frameLength = AVAudioFrameCount(n)
        let dst = chunk.int16ChannelData![0]
        for i in 0..<n { dst[i] = at + i < Int(all.frameLength) ? all.int16ChannelData![0][at + i] : 0 }
        sink(chunk)
        at += n
        Thread.sleep(forTimeInterval: 0.1)
      }
    }
  }

  /// Audio thread.
  private func heard(_ buffer: AVAudioPCMBuffer) {
    let level = ISAMicCapture.level(buffer)
    lock.lock()
    if #available(macOS 26.0, *), let speech = session as? ISASpeechSession { lock.unlock(); speech.feed(buffer) }
    else { pending.append(buffer); if pending.count > 300 { pending.removeFirst() }; lock.unlock() }
    DispatchQueue.main.async { [weak self] in
      guard let self, self.isListening else { return }
      self.buffers += 1
      self.peak = max(self.peak, level)
      let now = CACurrentMediaTime()
      if now - self.lastLevelSent > 0.045 { self.lastLevelSent = now; self.onLevel?(level) }
    }
  }

  private func result(_ text: String, isFinal: Bool, gen: Int) {
    guard isListening, generation == gen else { return }
    if isFinal {
      if !text.isEmpty { finalText += (finalText.isEmpty ? "" : " ") + text }
      volatileText = ""
    } else {
      volatileText = text
    }
    lastChange = CACurrentMediaTime()
    onText?(transcript)
  }

  private func check() {
    guard isListening else { return }
    let now = CACurrentMediaTime()
    let elapsed = now - startedAt
    if buffers == 0, elapsed > 2.5 { isaVoiceLog("no audio buffers"); fail(.noAudio); return }
    if !transcript.isEmpty {
      // Words, then a pause: done.
      if now - lastChange > 1.5 { onSilence?() }
      else if elapsed > 30 { onSilence?() }
    } else if elapsed > 7 {
      isaVoiceLog(String(format: "nothing recognised, %d buffers, peak level %.2f", buffers, peak))
      fail(.nothingHeard)
    }
  }

  private func fail(_ error: ISAVoiceError) {
    guard isListening else { return }
    isListening = false
    teardown()
    onError?(error)
  }

  /// Stops listening; `done` gets the final transcript (after the recogniser has finished).
  func stop(_ done: ((String) -> Void)? = nil) {
    guard isListening else { done?(transcript); return }
    isListening = false
    watchdog?.invalidate(); watchdog = nil
    mic?.stop(); mic = nil
    lock.lock()
    let s = session
    session = nil
    pending = []
    lock.unlock()
    isaVoiceLog(String(format: "stop after %.1f s, %d buffers, peak %.2f, %d characters", CACurrentMediaTime() - startedAt, buffers, peak, transcript.count))
    guard #available(macOS 26.0, *), let speech = s as? ISASpeechSession else { done?(transcript); return }
    speech.onResult = { [weak self] text, isFinal in
      DispatchQueue.main.async {
        guard let self else { return }
        if isFinal { if !text.isEmpty { self.finalText += (self.finalText.isEmpty ? "" : " ") + text }; self.volatileText = "" }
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
    watchdog?.invalidate(); watchdog = nil
    mic?.stop(); mic = nil
    lock.lock()
    let s = session
    session = nil
    pending = []
    lock.unlock()
    if #available(macOS 26.0, *), let speech = s as? ISASpeechSession { Task { await speech.cancel() } }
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
  private var loggedConvert = false
  private let continuation: AsyncStream<AnalyzerInput>.Continuation
  private let stream: AsyncStream<AnalyzerInput>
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
    isaVoiceLog("recognition format: \(format)")
    // Order matters: read results, prepare, then start. Started before it was prepared, the
    // analyzer held every result back until the input ended (no live words, "didn't catch that").
    let session = ISASpeechSession(transcriber: transcriber, format: format)
    session.run()
    try await session.analyzer.prepareToAnalyze(in: format)
    try await session.analyzer.start(inputSequence: session.stream)
    return session
  }

  private init(transcriber: SpeechTranscriber, format: AVAudioFormat) {
    self.transcriber = transcriber
    self.format = format
    analyzer = SpeechAnalyzer(modules: [transcriber])
    var c: AsyncStream<AnalyzerInput>.Continuation!
    stream = AsyncStream<AnalyzerInput> { c = $0 }
    continuation = c
  }

  private func run() {
    let transcriber = self.transcriber
    tasks.append(Task { [weak self] in
      do {
        for try await result in transcriber.results {
          let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
          if ISAAssistantListener.debugResults { isaVoiceLog("result final=\(result.isFinal) chars=\(text.count)") }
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
    if !loggedConvert { loggedConvert = true; isaVoiceLog("convert \(input) -> frames \(out.frameLength), error \(error.map { "\($0)" } ?? "none")") }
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
