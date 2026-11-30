// Bake-off: turn Japanese speech into English subtitles with three on-device engines and
// measure speed. Scoring against Netflix's subtitles is done by score.py.
//
//   swift run -c release bakeoff <clips-dir> <results-dir> [engines]
//   engines: comma list of whisper-translate, whisper-turbo, apple   (default: all)
//
// Writes <results-dir>/<engine>/<clip>.en.srt (+ .ja.srt when the engine transcribes Japanese)
// and <results-dir>/timings.tsv (engine, clip, audio seconds, processing seconds, first-text seconds).

import AVFoundation
import Foundation
import Speech
import Translation
import WhisperKit

struct Cue { var start: Double; var end: Double; var text: String }

func srt(_ cues: [Cue]) -> String {
  func ts(_ t: Double) -> String {
    let ms = Int((t * 1000).rounded())
    return String(format: "%02d:%02d:%02d,%03d", ms / 3_600_000, ms / 60_000 % 60, ms / 1000 % 60, ms % 1000)
  }
  return cues.enumerated().map { i, c in "\(i + 1)\n\(ts(c.start)) --> \(ts(c.end))\n\(c.text)\n" }
    .joined(separator: "\n")
}

/// Whisper emits special tokens like <|startoftranscript|> unless they are skipped; strip leftovers.
func clean(_ s: String) -> String {
  s.replacingOccurrences(of: "<\\|[^|]*\\|>", with: "", options: .regularExpression)
    .trimmingCharacters(in: .whitespacesAndNewlines)
}

// MARK: - Engines

func whisper(model: String, task: DecodingTask, wav: URL) async throws -> (cues: [Cue], firstText: Double) {
  let started = Date()
  var firstText = -1.0
  let pipe = try await WhisperKitHolder.shared.pipe(model)
  let options = DecodingOptions(
    verbose: false, task: task, language: "ja", temperature: 0,
    temperatureFallbackCount: 3, usePrefillPrompt: true, skipSpecialTokens: true,
    withoutTimestamps: false, chunkingStrategy: .vad)
  let results = try await pipe.transcribe(audioPath: wav.path, decodeOptions: options) { progress in
    if firstText < 0, !progress.text.isEmpty { firstText = Date().timeIntervalSince(started) }
    return nil
  }
  let cues = results.flatMap(\.segments).map { Cue(start: Double($0.start), end: Double($0.end), text: clean($0.text)) }
    .filter { !$0.text.isEmpty }
  return (cues, firstText)
}

/// Keeps loaded Whisper models between clips (loading large-v3 takes a while the first time).
actor WhisperKitHolder {
  static let shared = WhisperKitHolder()
  private var pipes: [String: WhisperKit] = [:]
  func pipe(_ model: String) async throws -> WhisperKit {
    if let p = pipes[model] { return p }
    let t = Date()
    let p = try await WhisperKit(WhisperKitConfig(model: model, verbose: false, logLevel: .error, prewarm: false, load: true, download: true))
    print("   loaded \(model) in \(String(format: "%.1f", Date().timeIntervalSince(t)))s")
    pipes[model] = p
    return p
  }
}

func appleTranscribe(wav: URL) async throws -> (cues: [Cue], firstText: Double) {
  let started = Date()
  let wanted = Locale(identifier: "ja-JP")
  guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: wanted) else {
    throw NSError(domain: "bakeoff", code: 1, userInfo: [NSLocalizedDescriptionKey: "SpeechTranscriber does not support Japanese here"])
  }
  let transcriber = SpeechTranscriber(locale: locale, preset: .transcription)
  if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
    print("   downloading Apple Japanese speech model…")
    try await request.downloadAndInstall()
  }
  let analyzer = SpeechAnalyzer(modules: [transcriber])
  let file = try AVAudioFile(forReading: wav)
  var firstText = -1.0
  let collector = Task { () -> [Cue] in
    var cues: [Cue] = []
    for try await r in transcriber.results {
      let text = String(r.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
      guard !text.isEmpty else { continue }
      if firstText < 0 { firstText = Date().timeIntervalSince(started) }
      cues.append(Cue(start: r.range.start.seconds, end: r.range.end.seconds, text: text))
    }
    return cues
  }
  if let last = try await analyzer.analyzeSequence(from: file) {
    try await analyzer.finalizeAndFinish(through: last)
  } else {
    try await analyzer.finalizeAndFinishThroughEndOfInput()
  }
  return (try await collector.value, firstText)
}

func translateToEnglish(_ cues: [Cue]) async throws -> [Cue] {
  let ja = Locale.Language(identifier: "ja"), en = Locale.Language(identifier: "en")
  let status = await LanguageAvailability().status(from: ja, to: en)
  guard status == .installed else {
    throw NSError(domain: "bakeoff", code: 2, userInfo: [NSLocalizedDescriptionKey:
      "Japanese→English translation languages are not installed (status: \(status)). Install them in System Settings → General → Language & Region → Translation Languages."])
  }
  let session = TranslationSession(installedSource: ja, target: en, preferredStrategy: .highFidelity)
  let requests = cues.map { TranslationSession.Request(sourceText: $0.text) }
  let responses = try await session.translations(from: requests)
  return zip(cues, responses).map { Cue(start: $0.start, end: $0.end, text: $1.targetText) }
}

/// The app's engine (iina/ISAAutoSubtitleEngine.swift), fed 5 s buffers stamped with their time,
/// starting at `offset` seconds (to check that absolute movie times come back correctly).
func appleStream(wav: URL, offset: Double = 0) async throws -> (cues: [ISACue], firstText: Double) {
  let started = Date()
  let file = try AVAudioFile(forReading: wav, commonFormat: .pcmFormatFloat32, interleaved: false)
  let engine = try await ISAAutoSubtitleEngine.make()
  let lock = NSLock()
  var cues: [ISACue] = [], first = -1.0
  engine.start(onCues: { batch in
    lock.lock(); if first < 0 { first = Date().timeIntervalSince(started) }; cues += batch; lock.unlock()
  }, onError: { print("   engine error: \($0.localizedDescription)") })
  let chunk = AVAudioFrameCount(16_000 * 5)
  var position = 0.0
  while file.framePosition < file.length, let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: chunk) {
    try file.read(into: buf, frameCount: min(chunk, AVAudioFrameCount(file.length - file.framePosition)))
    if buf.frameLength == 0 { break }
    engine.feed(samples: UnsafeBufferPointer(start: buf.floatChannelData![0], count: Int(buf.frameLength)), startTime: offset + position)
    position += Double(buf.frameLength) / 16_000
  }
  await engine.finishInput()
  try await Task.sleep(nanoseconds: 1_500_000_000)   // let the last translations land
  lock.lock(); defer { lock.unlock() }
  return (cues.sorted { $0.start < $1.start }.map { ISACue(start: $0.start - offset, end: $0.end - offset, text: $0.text, source: $0.source) }, first)
}

// MARK: - Main

let args = CommandLine.arguments
guard args.count >= 3 else {
  print("usage: bakeoff <clips-dir> <results-dir> [whisper-translate,whisper-turbo,apple]"); exit(2)
}
let clipsDir = URL(fileURLWithPath: args[1]), resultsDir = URL(fileURLWithPath: args[2])
let engines = (args.count > 3 ? args[3] : "whisper-translate,whisper-turbo,apple").split(separator: ",").map(String.init)
let clips = try FileManager.default.contentsOfDirectory(atPath: clipsDir.path).filter { $0.hasSuffix(".wav") }.sorted()
try FileManager.default.createDirectory(at: resultsDir, withIntermediateDirectories: true)
let timingsURL = resultsDir.appendingPathComponent("timings.tsv")
if !FileManager.default.fileExists(atPath: timingsURL.path) {
  try "engine\tclip\taudio_s\tasr_s\ttranslate_s\tfirst_text_s\n".write(to: timingsURL, atomically: true, encoding: .utf8)
}

for engine in engines {
  let outDir = resultsDir.appendingPathComponent(engine)
  try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
  for clip in clips {
    let wav = clipsDir.appendingPathComponent(clip)
    let name = (clip as NSString).deletingPathExtension
    let audioSeconds = try AVAudioFile(forReading: wav).duration
    print("==> \(engine) \(name)")
    do {
      var jaCues: [Cue]? = nil, enCues: [Cue] = [], first = -1.0
      let t0 = Date()
      switch engine {
      case "whisper-translate":
        (enCues, first) = try await whisper(model: "openai_whisper-large-v3", task: .translate, wav: wav)
      case "whisper-turbo":
        let r = try await whisper(model: "openai_whisper-large-v3-v20240930", task: .transcribe, wav: wav)
        jaCues = r.cues; first = r.firstText
      case "apple":
        let r = try await appleTranscribe(wav: wav)
        jaCues = r.cues; first = r.firstText
      case "apple-stream":
        // offset 1000 s: proves results come back in movie time, then shifted back for scoring
        let r = try await appleStream(wav: wav, offset: 1000)
        enCues = r.cues.map { Cue(start: $0.start, end: $0.end, text: $0.text) }
        try srt(r.cues.map { Cue(start: $0.start, end: $0.end, text: $0.source) })
          .write(to: outDir.appendingPathComponent("\(name).ja.srt"), atomically: true, encoding: .utf8)
        first = r.firstText
      default:
        print("   unknown engine"); continue
      }
      let asr = Date().timeIntervalSince(t0)
      var translate = 0.0
      if let ja = jaCues {
        try srt(ja).write(to: outDir.appendingPathComponent("\(name).ja.srt"), atomically: true, encoding: .utf8)
        let t1 = Date()
        enCues = try await translateToEnglish(ja)
        translate = Date().timeIntervalSince(t1)
      }
      try srt(enCues).write(to: outDir.appendingPathComponent("\(name).en.srt"), atomically: true, encoding: .utf8)
      let line = "\(engine)\t\(name)\t\(String(format: "%.1f", audioSeconds))\t\(String(format: "%.2f", asr))\t\(String(format: "%.2f", translate))\t\(String(format: "%.2f", first))\n"
      let h = try FileHandle(forWritingTo: timingsURL); h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try h.close()
      print("   asr \(String(format: "%.1f", asr))s, translate \(String(format: "%.1f", translate))s for \(String(format: "%.0f", audioSeconds))s audio, \(enCues.count) cues")
    } catch {
      print("   FAILED: \(error.localizedDescription)")
    }
  }
}

extension AVAudioFile {
  var duration: Double { Double(length) / fileFormat.sampleRate }
}
