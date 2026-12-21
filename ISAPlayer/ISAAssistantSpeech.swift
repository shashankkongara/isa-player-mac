//
//  ISAAssistantSpeech.swift
//  ISA Player
//
//  Isa's speaking voice. Answers to spoken questions are read out sentence by sentence while
//  the answer streams in, with one of these voices:
//   - Gemini (Google's Gemini 3.8 Flash TTS, the same Gemini key; default when a Gemini key is saved),
//   - ElevenLabs (optional key under Extra keys),
//   - the best voice installed on this Mac (offline; also the fallback when a cloud voice fails).
//  OpenAI's speech models are left out: they shut down on 6 January 2027 and their replacement is
//  the Realtime API, not a text-to-speech endpoint.
//
//  All audio goes through one output-only AVAudioEngine (never the microphone), so the orb can
//  follow the real speech level and a stop is instant. Only the answer text is sent to the voice
//  service; nothing is stored.
//
//  Also here: the cleaner that turns an answer into plain spoken text, and the pause detector for
//  dictation (when to send a spoken question).
//

import AVFoundation
import Cocoa

// MARK: - Engines and voices

enum ISAVoiceEngine: String, CaseIterable {
  case auto, gemini, elevenlabs, mac

  var title: String {
    switch self {
    case .auto: return "Automatic"
    case .gemini: return "Gemini"
    case .elevenlabs: return "ElevenLabs"
    case .mac: return "Mac"
    }
  }

  var defaultVoice: String {
    switch self {
    case .gemini: return "Sulafat"
    case .elevenlabs: return "EXAVITQu4vr4xnSDxMaL"
    case .auto, .mac: return ""
    }
  }

  struct Voice { let id: String; let name: String; let hint: String }

  /// A handful of good voices per engine (warm, natural ones first).
  var voices: [Voice] {
    switch self {
    case .gemini:
      return [Voice(id: "Sulafat", name: "Sulafat", hint: "Warm"),
              Voice(id: "Achernar", name: "Achernar", hint: "Soft"),
              Voice(id: "Aoede", name: "Aoede", hint: "Breezy"),
              Voice(id: "Vindemiatrix", name: "Vindemiatrix", hint: "Gentle"),
              Voice(id: "Despina", name: "Despina", hint: "Smooth"),
              Voice(id: "Leda", name: "Leda", hint: "Youthful"),
              Voice(id: "Achird", name: "Achird", hint: "Friendly"),
              Voice(id: "Sadaltager", name: "Sadaltager", hint: "Knowledgeable")]
    case .elevenlabs:
      return [Voice(id: "EXAVITQu4vr4xnSDxMaL", name: "Sarah", hint: "Soft, warm"),
              Voice(id: "cgSgspJ2msm6clMCkdW9", name: "Jessica", hint: "Bright"),
              Voice(id: "FGY2WhTYpPnrIDTdsKH5", name: "Laura", hint: "Upbeat"),
              Voice(id: "XrExE9yKIg1WjnnlVkGX", name: "Matilda", hint: "Friendly"),
              Voice(id: "Xb7hH8MSUJpSbSDYk0k2", name: "Alice", hint: "Clear, British"),
              Voice(id: "nPczCjzI2devNBz1zQrb", name: "Brian", hint: "Deep"),
              Voice(id: "JBFqnCBsd6RMkjVDRZzb", name: "George", hint: "Warm, British")]
    case .mac:
      return ISAVoiceEngine.macVoices.prefix(8).map {
        Voice(id: $0.identifier, name: $0.name, hint: ISAVoiceEngine.qualityName($0.quality))
      }
    case .auto:
      return []
    }
  }

  /// The engine that will actually speak: Automatic picks Gemini when a Gemini key is saved, then
  /// ElevenLabs, then the Mac; a cloud engine without its key falls back to the Mac.
  var resolved: ISAVoiceEngine {
    switch self {
    case .auto:
      if ISAAssistantKeychain.usable(.gemini) { return .gemini }
      if ISAAssistantKeychain.usable(.elevenlabs) { return .elevenlabs }
      return .mac
    case .gemini: return ISAAssistantKeychain.usable(.gemini) ? .gemini : .mac
    case .elevenlabs: return ISAAssistantKeychain.usable(.elevenlabs) ? .elevenlabs : .mac
    case .mac: return .mac
    }
  }

  static func qualityName(_ q: AVSpeechSynthesisVoiceQuality) -> String {
    switch q {
    case .premium: return "Premium"
    case .enhanced: return "Enhanced"
    default: return "Compact"
    }
  }

  /// English system voices, best first (no novelty or personal voices).
  static var macVoices: [AVSpeechSynthesisVoice] {
    if let known { return known }
    watchVoices()
    let list = findVoices()
    if #available(macOS 14.0, *) { known = list }
    return list
  }
  private static func watchVoices() {
    guard #available(macOS 14.0, *), watch == nil else { return }
    watch = NotificationCenter.default.addObserver(forName: AVSpeechSynthesizer.availableVoicesDidChangeNotification, object: nil, queue: .main) { _ in known = nil }
  }
  /// Fetches the list ahead of need, away from the main thread: the first time the system takes 75 ms or more.
  static func warmVoices() {
    guard #available(macOS 14.0, *), known == nil, !warming else { return }
    warming = true
    watchVoices()
    DispatchQueue.global(qos: .utility).async {
      let list = findVoices()
      DispatchQueue.main.async { _ = known ?? { known = list; return list }(); warming = false }
    }
  }
  private static var warming = false
  /// Asking the system takes about 30 ms, and Isa's settings need the list several times.
  private static var known: [AVSpeechSynthesisVoice]?
  private static var watch: Any?

  private static func findVoices() -> [AVSpeechSynthesisVoice] {
    func excluded(_ v: AVSpeechSynthesisVoice) -> Bool {
      if #available(macOS 14.0, *) { return v.voiceTraits.contains(.isNoveltyVoice) || v.voiceTraits.contains(.isPersonalVoice) }
      return false
    }
    func rank(_ v: AVSpeechSynthesisVoice) -> Int {
      var r = 0
      switch v.quality { case .premium: r += 300; case .enhanced: r += 200; default: break }
      if v.language == "en-US" { r += 20 } else if v.language == "en-GB" { r += 10 }
      // Siri-quality and the newer natural voices first among equals.
      if v.identifier.contains("siri") || v.identifier.contains("Siri") { r += 40 }
      return r
    }
    return AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") && !excluded($0) }
      .sorted { rank($0) > rank($1) }
  }

  /// Only compact voices are installed: a better one can be downloaded in System Settings.
  static var onlyCompactMacVoices: Bool { !macVoices.contains { $0.quality != .default } }

  static let spokenContentSettings = URL(string: "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?SpokenContent")!

  static func macVoice(_ id: String) -> AVSpeechSynthesisVoice? {
    (id.isEmpty ? nil : AVSpeechSynthesisVoice(identifier: id)) ?? macVoices.first ?? AVSpeechSynthesisVoice(language: "en-US")
  }

  /// Speed: time-stretch for the cloud voices (0 slower, 1 natural, 2 faster).
  static func playbackRate(_ speed: Int) -> Float { [0.92, 1.0, 1.1][min(2, max(0, speed))] }
  /// Speech rate for the Mac voice (its default is a little quick for conversation).
  static func macRate(_ speed: Int) -> Float { AVSpeechUtteranceDefaultSpeechRate * [0.84, 0.92, 1.02][min(2, max(0, speed))] }
  /// Delivery asked of Gemini.
  static func geminiStyle(_ speed: Int) -> String {
    ["warm, natural and conversational, like a friend beside you; relaxed and unhurried",
     "warm, natural and conversational, like a friend beside you; easy, relaxed pace",
     "warm, natural and conversational, like a friend beside you; brisk but clear"][min(2, max(0, speed))]
  }

  static let previewSentence = "Hi, I'm Isa. Ask me anything about what you're watching."
}

// MARK: - Spoken text

enum ISASpokenText {
  /// An answer as plain words to read aloud: no Markdown, links, URLs, source lists, citations or
  /// symbols that a voice would read out.
  static func clean(_ s: String) -> String {
    var lines: [String] = []
    for raw in s.components(separatedBy: .newlines) {
      var t = raw.trimmingCharacters(in: .whitespaces)
      // Source lists and headings that only make sense on screen.
      if t.range(of: #"^(sources?|references|links)\s*:"#, options: [.regularExpression, .caseInsensitive]) != nil { break }
      t = t.replacingOccurrences(of: #"!\[[^\]]*\]\([^)]*\)"#, with: "", options: .regularExpression)
      t = t.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression)
      t = t.replacingOccurrences(of: #"https?://\S+"#, with: "", options: .regularExpression)
      t = t.replacingOccurrences(of: #"\[\d+(,\s*\d+)*\]"#, with: "", options: .regularExpression)   // [1], [2, 3]
      t = t.replacingOccurrences(of: #"^#{1,6}\s*"#, with: "", options: .regularExpression)
      t = t.replacingOccurrences(of: #"^>\s*"#, with: "", options: .regularExpression)
      t = t.replacingOccurrences(of: #"^([-•*+]|\d+[.)])\s+"#, with: "", options: .regularExpression)
      t = t.replacingOccurrences(of: #"[*_`~]{1,3}"#, with: "", options: .regularExpression)
      t = t.replacingOccurrences(of: #"\bS(\d{1,2})\s?E(\d{1,3})\b"#, with: "season $1, episode $2", options: .regularExpression)
      t = t.replacingOccurrences(of: " & ", with: " and ")
      t = t.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
      t = t.replacingOccurrences(of: #"\s+([.,!?;:])"#, with: "$1", options: .regularExpression)
      if t.isEmpty || t.rangeOfCharacter(from: .alphanumerics) == nil { continue }
      // A list item without its own full stop still needs a pause after it.
      if let last = t.last, !".!?:;,".contains(last) { t += "." }
      lines.append(t)
    }
    return lines.joined(separator: " ")
  }

  /// Whole sentences from the start of `text`, and the rest still being written.
  static func sentences(_ text: String) -> (done: [String], rest: String) {
    var done: [String] = []
    var rest = text
    while let r = rest.range(of: #"([.!?]["”')\]]?)(\s+|$)|\n"#, options: .regularExpression),
          r.upperBound < rest.endIndex || rest.hasSuffix("\n") {
      let s = String(rest[..<r.upperBound])
      rest = String(rest[r.upperBound...])
      if s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
      done.append(s)
    }
    // A very long stretch with no full stop: break it at a comma so speech can start.
    if rest.count > 240, let comma = rest.range(of: ", ", options: .backwards, range: rest.startIndex..<rest.index(rest.startIndex, offsetBy: 240)) {
      done.append(String(rest[..<comma.upperBound]))
      rest = String(rest[comma.upperBound...])
    }
    return (done, rest)
  }
}

// MARK: - Pause detection for dictation

/// Decides when a dictated question is finished: only after `pause` seconds with neither new
/// recognised words nor the sound of speech, so a breath or a 1–2 s pause mid-sentence never sends.
/// Steady noise (a fan, the film) cannot hold it open forever: words that stop changing for
/// `pause + 3` s send anyway.
struct ISAPauseDetector {
  enum State: Equatable { case waiting, listening, soon(Double), send, nothingHeard }
  let pause: Double
  private(set) var start: Double
  private(set) var lastText: Double
  private(set) var lastVoice: Double
  private(set) var floor: Float = 1
  private(set) var hasText = false

  init(pause: Double, now: Double) {
    self.pause = pause
    start = now; lastText = now; lastVoice = now; lastWords = now
  }

  mutating func level(_ level: Float, at now: Double) {
    // Noise floor: drops at once to quieter levels, rises only slowly.
    if level < floor { floor = level } else { floor += (level - floor) * 0.01 }
    if level > max(0.22, floor + 0.16) { lastVoice = now }
  }

  /// How late the recogniser's words can come after they were spoken (measured up to ~3 s).
  static let recogniserLag = 4.0
  /// When words last arrived, whatever the microphone level said (for noisy rooms).
  private(set) var lastWords: Double

  mutating func text(_ transcript: String, at now: Double) {
    // The recogniser delivers words a second or two after they were spoken. When the level shows
    // the voice recently, the words belong to that moment, not to now (otherwise a real pause
    // looks shorter than it is). Only when the level saw nothing (soft voice) do words count now.
    lastText = now - lastVoice < ISAPauseDetector.recogniserLag ? lastVoice : now
    lastWords = now
    hasText = !transcript.isEmpty
  }

  func state(at now: Double) -> State {
    guard hasText else { return now - start > 8 ? .nothingHeard : .waiting }
    if now - start > 300 { return .send }   // five minutes: enough for any question
    let quiet = now - max(lastText, lastVoice)
    if quiet >= pause || now - lastWords >= pause + 3 { return .send }
    let left = pause - quiet
    return left <= 1 ? .soon(max(0, left)) : .listening
  }
}

// MARK: - Speaker

/// Reads answers aloud sentence by sentence as they stream in. `feed`/`finish`/`stop` may be called
/// from any thread; callbacks arrive on the main thread.
final class ISAAssistantSpeaker: @unchecked Sendable {
  /// Speaking started or stopped.
  var onSpeaking: ((Bool) -> Void)?
  /// Speech loudness 0…1, about 20 times a second while speaking (for the orb).
  var onLevel: ((Float) -> Void)?

  /// Test hook: time from the first words of an answer to its first sound, per answer.
  private(set) var firstAudioDelays: [Double] = []
  private(set) var lastEngineUsed: ISAVoiceEngine?
  private(set) var lastError: String?

  private let lock = NSLock()
  private var pending = ""
  private var queue: [String] = []
  private var finished = false
  private var generation = 0
  private var worker: Task<Void, Never>?
  private var answerStarted: Double?
  private var firstAudioDone = false
  private var useMacForRest = false
  private var spokeAnything = false
  /// Engine and voice for this answer (a preview may pick others).
  private var engineChoice: ISAVoiceEngine?
  private var voiceChoice: String?

  // Audio (touched under `lock` or on `audioQueue`).
  private let audioQueue = DispatchQueue(label: "com.isaplayer.voice-out", qos: .userInteractive)
  private var engine: AVAudioEngine?
  private var node: AVAudioPlayerNode?
  private var stretch: AVAudioUnitTimePitch?
  private let format = AVAudioFormat(standardFormatWithSampleRate: 24000, channels: 1)!
  private var scheduled = 0
  private var speaking = false
  private var lastLevelSent = 0.0
  private var idleCheck: DispatchWorkItem?
  private var configObserver: NSObjectProtocol?

  var isSpeaking: Bool { lock.lock(); defer { lock.unlock() }; return speaking }

  deinit {
    if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
    engine?.stop()
  }

  // MARK: Text in

  func feed(_ text: String) {
    lock.lock()
    if answerStarted == nil { answerStarted = CACurrentMediaTime() }
    pending += text
    let (done, rest) = ISASpokenText.sentences(pending)
    pending = rest
    queue.append(contentsOf: done)
    lock.unlock()
    if !done.isEmpty { startWorker() }
  }

  func finish() {
    lock.lock()
    if !pending.isEmpty { queue.append(pending); pending = "" }
    finished = true
    lock.unlock()
    startWorker()
    scheduleIdleCheck()
  }

  /// Speaks one sentence with a given engine and voice (the settings' Preview button).
  func preview(engine: ISAVoiceEngine, voice: String) {
    stop()
    lock.lock()
    engineChoice = engine.resolved
    voiceChoice = voice
    lock.unlock()
    feed(ISAVoiceEngine.previewSentence + " ")
    finish()
  }

  func stop() {
    lock.lock()
    generation += 1
    pending = ""; queue = []; finished = false
    worker?.cancel(); worker = nil
    answerStarted = nil; firstAudioDone = false; useMacForRest = false; spokeAnything = false
    engineChoice = nil; voiceChoice = nil
    scheduled = 0
    let node = self.node
    lock.unlock()
    audioQueue.async { node?.stop() }
    setSpeaking(false)
  }

  // MARK: Worker

  private func startWorker() {
    lock.lock()
    guard worker == nil, !queue.isEmpty else { lock.unlock(); return }
    let gen = generation
    worker = Task.detached(priority: .userInitiated) { [weak self] in await self?.work(gen) }
    lock.unlock()
  }

  private func work(_ gen: Int) async {
    while true {
      lock.lock()
      guard gen == generation, !Task.isCancelled else { lock.unlock(); return }
      if queue.isEmpty { worker = nil; lock.unlock(); scheduleIdleCheck(); return }
      // The first sentence alone (sound starts sooner), then whatever has gathered, in one piece
      // (smoother delivery, fewer requests).
      var chunk = queue.removeFirst()
      if spokeAnything {
        while let next = queue.first, chunk.count + next.count < 600 { chunk += next; queue.removeFirst() }
      }
      spokeAnything = true
      let engine = useMacForRest ? .mac : (engineChoice ?? ISAAssistantSettings.voiceEngine.resolved)
      let voice = voiceChoice ?? ISAAssistantSettings.voice(for: engine)
      lock.unlock()

      let text = ISASpokenText.clean(chunk)
      guard !text.isEmpty else { continue }
      lastEngineUsed = engine
      let speed = ISAAssistantSettings.voiceSpeed
      do {
        switch engine {
        case .gemini, .auto:
          try await speakGemini(text, voice: voice, speed: speed, gen: gen)
        case .elevenlabs:
          try await speakElevenLabs(text, voice: voice, speed: speed, gen: gen)
        case .mac:
          await speakMac(text, voice: voice, speed: speed, gen: gen)
        }
      } catch {
        if Task.isCancelled || gen != currentGeneration { return }
        // The cloud voice failed: this sentence and the rest of the answer in the Mac voice.
        lastError = "\(engine.title) voice: \(error.localizedDescription)"
        isaVoiceLog("voice fallback to Mac: \(engine.rawValue) \(type(of: error))")
        lock.lock(); useMacForRest = true; lock.unlock()
        await speakMac(text, voice: "", speed: speed, gen: gen)
      }
    }
  }

  private var currentGeneration: Int { lock.lock(); defer { lock.unlock() }; return generation }

  // MARK: Gemini

  static let geminiModels = ["gemini-3.8-flash-tts", "gemini-3.8-flash-lite-tts"]
  static var geminiModel: String { geminiModels[ISAAssistantSettings.geminiVoiceQuality] }

  static func geminiBody(_ text: String, voice: String, speed: Int) -> [String: Any] {
    ["contents": [["role": "user", "parts": [["text": text, "speechMetadata": ["style": ISAVoiceEngine.geminiStyle(speed)]]]]],
     "generationConfig": ["responseModalities": ["AUDIO"],
                          "speechConfig": ["voiceConfig": ["voice": voice]]]]
  }

  /// Older request shape (prebuilt voice name, no style), in case a model refuses the new one.
  static func geminiLegacyBody(_ text: String, voice: String) -> [String: Any] {
    ["contents": [["role": "user", "parts": [["text": text]]]],
     "generationConfig": ["responseModalities": ["AUDIO"],
                          "speechConfig": ["voiceConfig": ["prebuiltVoiceConfig": ["voiceName": voice]]]]]
  }

  /// Audio chunks of one streamed Gemini event: raw 16-bit PCM and its sample rate.
  static func geminiAudio(_ event: [String: Any]) -> [(Data, Double)] {
    var out: [(Data, Double)] = []
    for c in event["candidates"] as? [[String: Any]] ?? [] {
      for p in (c["content"] as? [String: Any])?["parts"] as? [[String: Any]] ?? [] {
        guard let inline = p["inlineData"] as? [String: Any], let b64 = inline["data"] as? String,
              let data = Data(base64Encoded: b64) else { continue }
        let mime = inline["mimeType"] as? String ?? ""
        var rate = 24000.0
        if let r = mime.range(of: #"rate=(\d+)"#, options: .regularExpression) {
          rate = Double(mime[r].dropFirst(5)) ?? 24000
        }
        // A WAV file (unary answers) carries a 44-byte header.
        if data.count > 44, data.prefix(4) == Data("RIFF".utf8) { out.append((data.dropFirst(44), rate)) }
        else { out.append((data, rate)) }
      }
    }
    return out
  }

  private func speakGemini(_ text: String, voice: String, speed: Int, gen: Int) async throws {
    guard let key = ISAAssistantKeychain.key(.gemini) else { throw ISAAssistantError("no Gemini key") }
    let base = ISAAssistantHTTP.base("gemini", "https://generativelanguage.googleapis.com")
    let url = URL(string: "\(base)/v1beta/models/\(ISAAssistantSpeaker.geminiModel):streamGenerateContent?alt=sse")!
    var lastError: Error?
    for body in [ISAAssistantSpeaker.geminiBody(text, voice: voice, speed: speed), ISAAssistantSpeaker.geminiLegacyBody(text, voice: voice)] {
      var request = try ISAAssistantHTTP.jsonRequest(url, body: body, headers: ["x-goog-api-key": key])
      request.timeoutInterval = 10
      var got = false
      do {
        for try await event in ISAAssistantHTTP.events(request) {
          if Task.isCancelled || gen != currentGeneration { return }
          for (pcm, rate) in ISAAssistantSpeaker.geminiAudio(event) { got = true; play(int16: pcm, rate: rate, rateFactor: ISAVoiceEngine.playbackRate(speed), gen: gen) }
        }
        if got { await drain(gen); return }
        lastError = ISAAssistantError("no audio in the answer")
      } catch {
        if Task.isCancelled { return }
        lastError = error
        // Only a refused request shape is worth a second try.
        guard "\(error)".contains("(400)") || "\(error)".contains("400") else { throw error }
      }
    }
    throw lastError ?? ISAAssistantError("no audio")
  }

  // MARK: ElevenLabs

  static let elevenModel = "eleven_v4_turbo"

  static func elevenBody(_ text: String, speed: Int) -> [String: Any] {
    ["text": text, "model_id": elevenModel,
     "voice_settings": ["stability": 0.45, "similarity_boost": 0.8, "style": 0.15, "use_speaker_boost": true,
                        "speed": [0.92, 1.0, 1.1][min(2, max(0, speed))]]]
  }

  private func speakElevenLabs(_ text: String, voice: String, speed: Int, gen: Int) async throws {
    guard let key = ISAAssistantKeychain.key(.elevenlabs) else { throw ISAAssistantError("no ElevenLabs key") }
    let base = ISAAssistantHTTP.base("elevenlabs", "https://api.elevenlabs.io")
    let id = voice.isEmpty ? ISAVoiceEngine.elevenlabs.defaultVoice : voice
    let url = URL(string: "\(base)/v1/text-to-speech/\(id)/stream?output_format=pcm_24000")!
    var request = try ISAAssistantHTTP.jsonRequest(url, body: ISAAssistantSpeaker.elevenBody(text, speed: speed), headers: ["xi-api-key": key])
    request.timeoutInterval = 10
    let (bytes, response) = try await ISAAssistantHTTP.session.bytes(for: request)
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    if status != 200 {
      var body = Data()
      for try await b in bytes { body.append(b); if body.count > 16 * 1024 { break } }
      throw ISAAssistantError(ISAAssistantHTTP.errorMessage(status: status, body: body))
    }
    var chunk = Data()
    chunk.reserveCapacity(9600)
    for try await b in bytes {
      if Task.isCancelled || gen != currentGeneration { return }
      chunk.append(b)
      if chunk.count >= 9600 { play(int16: chunk, rate: 24000, rateFactor: 1, gen: gen); chunk = Data() }
    }
    if chunk.count >= 2 { play(int16: chunk.prefix(chunk.count & ~1), rate: 24000, rateFactor: 1, gen: gen) }
    await drain(gen)
  }

  // MARK: Mac voice

  private func speakMac(_ text: String, voice: String, speed: Int, gen: Int) async {
    let utterance = AVSpeechUtterance(string: text)
    utterance.voice = ISAVoiceEngine.macVoice(voice)
    utterance.rate = ISAVoiceEngine.macRate(speed)
    utterance.postUtteranceDelay = 0.05
    let synth = AVSpeechSynthesizer()
    var converter: AVAudioConverter?
    await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
      var resumed = false
      synth.write(utterance) { [weak self] buffer in
        guard let self, let pcm = buffer as? AVAudioPCMBuffer else { return }
        if pcm.frameLength == 0 || gen != self.currentGeneration {
          if !resumed { resumed = true; c.resume() }
          return
        }
        if converter == nil || converter?.inputFormat != pcm.format { converter = AVAudioConverter(from: pcm.format, to: self.format) }
        if let converter, let out = ISAAssistantSpeaker.convert(pcm, with: converter, to: self.format) {
          self.schedule(out, rateFactor: 1, gen: gen)
        }
      }
    }
    await drain(gen)
  }

  static func convert(_ buffer: AVAudioPCMBuffer, with converter: AVAudioConverter, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
    let ratio = format.sampleRate / buffer.format.sampleRate
    guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 256) else { return nil }
    var fed = false
    var error: NSError?
    converter.convert(to: out, error: &error) { _, status in
      if fed { status.pointee = .noDataNow; return nil }
      fed = true; status.pointee = .haveData; return buffer
    }
    return error == nil && out.frameLength > 0 ? out : nil
  }

  // MARK: Playback

  /// 16-bit little-endian mono PCM at `rate` → the output.
  private func play(int16 data: Data, rate: Double, rateFactor: Float, gen: Int) {
    let frames = data.count / 2
    guard frames > 0, let src = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false),
          let buf = AVAudioPCMBuffer(pcmFormat: src, frameCapacity: AVAudioFrameCount(frames)) else { return }
    buf.frameLength = AVAudioFrameCount(frames)
    let dst = buf.floatChannelData![0]
    data.withUnsafeBytes { raw in
      let p = raw.bindMemory(to: Int16.self)
      for i in 0..<frames { dst[i] = Float(Int16(littleEndian: p[i])) / 32768 }
    }
    if rate == format.sampleRate { schedule(buf, rateFactor: rateFactor, gen: gen); return }
    if let conv = AVAudioConverter(from: src, to: format), let out = ISAAssistantSpeaker.convert(buf, with: conv, to: format) {
      schedule(out, rateFactor: rateFactor, gen: gen)
    }
  }

  private func ensureEngine() -> (AVAudioEngine, AVAudioPlayerNode, AVAudioUnitTimePitch)? {
    if let engine, let node, let stretch {
      if !engine.isRunning { try? engine.start() }
      return engine.isRunning ? (engine, node, stretch) : nil
    }
    // Output only: the input node is never touched, so the microphone is never opened here.
    let e = AVAudioEngine()
    let n = AVAudioPlayerNode()
    let t = AVAudioUnitTimePitch()
    e.attach(n); e.attach(t)
    e.connect(n, to: t, format: format)
    e.connect(t, to: e.mainMixerNode, format: format)
    e.mainMixerNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self] buffer, _ in self?.meter(buffer) }
    e.prepare()
    do { try e.start() } catch { isaVoiceLog("voice output did not start: \(error)"); return nil }
    // The output device changed (headphones): start again on the next sentence.
    configObserver = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: e, queue: nil) { [weak self] _ in
      self?.audioQueue.async { try? self?.engine?.start() }
    }
    engine = e; node = n; stretch = t
    return (e, n, t)
  }

  private func schedule(_ buffer: AVAudioPCMBuffer, rateFactor: Float, gen: Int) {
    audioQueue.async { [weak self] in
      guard let self else { return }
      self.lock.lock()
      guard gen == self.generation else { self.lock.unlock(); return }
      self.scheduled += 1
      var delay: Double?
      if !self.firstAudioDone, let start = self.answerStarted { self.firstAudioDone = true; delay = CACurrentMediaTime() - start }
      self.lock.unlock()
      if let delay { self.firstAudioDelays.append(delay); isaVoiceLog(String(format: "first sound %.0f ms after the first words", delay * 1000)) }
      guard let (_, node, stretch) = self.ensureEngine() else {
        self.lock.lock(); self.scheduled -= 1; self.lock.unlock(); return
      }
      stretch.rate = rateFactor
      node.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in self?.played(gen) }
      if !node.isPlaying { node.play() }
      self.setSpeaking(true)
    }
  }

  private func played(_ gen: Int) {
    lock.lock()
    if gen == generation { scheduled = max(0, scheduled - 1) }
    lock.unlock()
    scheduleIdleCheck()
  }

  /// Waits until everything scheduled so far has been heard (or a stop).
  private func drain(_ gen: Int) async {
    while true {
      lock.lock()
      let busy = scheduled > 0 && gen == generation
      lock.unlock()
      if !busy || Task.isCancelled { return }
      // Ask for the next sentence a little before this one ends: the gap stays short.
      if remainingSeconds() < 0.6 { return }
      try? await Task.sleep(nanoseconds: 40_000_000)
    }
  }

  private func remainingSeconds() -> Double {
    // Roughly: scheduled buffers are 0.1–0.5 s each.
    lock.lock(); defer { lock.unlock() }
    return Double(scheduled) * 0.2
  }

  /// "Not speaking" only once nothing is playing, nothing is waiting and the answer is complete
  /// (or nothing new arrived for 3 s), so the film isn't turned up and down between sentences.
  private func scheduleIdleCheck() {
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.idleCheck?.cancel()
      let item = DispatchWorkItem { [weak self] in
        guard let self else { return }
        self.lock.lock()
        let idle = self.scheduled == 0 && self.queue.isEmpty && self.worker == nil
        let done = self.finished || self.answerStarted == nil
        self.lock.unlock()
        if idle && done { self.lock.lock(); self.finished = false; self.answerStarted = nil; self.firstAudioDone = false
                          self.useMacForRest = false; self.spokeAnything = false; self.engineChoice = nil; self.voiceChoice = nil
                          self.lock.unlock()
                          self.setSpeaking(false) }
        else if idle { self.idleCheck = DispatchWorkItem { [weak self] in self?.setSpeaking(false) }
                       DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: self.idleCheck!) }
      }
      self.idleCheck = item
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: item)
    }
  }

  private func setSpeaking(_ on: Bool) {
    lock.lock()
    let changed = speaking != on
    speaking = on
    lock.unlock()
    guard changed else { return }
    DispatchQueue.main.async { [weak self] in
      if !on { self?.onLevel?(0) }
      self?.onSpeaking?(on)
    }
  }

  private func meter(_ buffer: AVAudioPCMBuffer) {
    guard let data = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
    let now = CACurrentMediaTime()
    guard now - lastLevelSent > 0.05 else { return }
    lastLevelSent = now
    var sum: Float = 0
    let n = Int(buffer.frameLength)
    for i in 0..<n { sum += data[i] * data[i] }
    let rms = sqrt(sum / Float(n))
    let level = max(0, min(1, (20 * log10(max(rms, 1e-7)) + 50) / 38))
    DispatchQueue.main.async { [weak self] in
      guard let self, self.isSpeaking else { return }
      self.onLevel?(level)
    }
  }
}
