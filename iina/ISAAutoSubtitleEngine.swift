//
//  ISAAutoSubtitleEngine.swift
//  ISA Player
//
//  Turns Japanese speech into English subtitle cues, on device:
//  audio buffers (with their movie time) → Apple SpeechTranscriber (Japanese) → split into
//  subtitle-sized sentences using word timings → Apple Translation (Japanese → English).
//
//  Chosen by the bake-off in isa-lab/bakeoff: best Japanese accuracy, English on par with
//  Whisper + Apple Translation, ~120x real time for speech-to-text, no model download.
//  This file has no dependency on the rest of the app, so the bake-off tool compiles it too.
//

import AVFoundation
import CoreMedia
import Foundation
import Speech
import Translation

struct ISACue: Codable, Sendable, Equatable {
  var start: Double
  var end: Double
  var text: String       // English
  var source: String     // Japanese, kept for debugging and re-translation
}

@available(macOS 26.4, *)
enum ISAAutoSubtitleError: LocalizedError {
  case languageUnsupported, translationNotInstalled(String)
  var errorDescription: String? {
    switch self {
    case .languageUnsupported: return "Japanese speech recognition isn't available on this Mac."
    case .translationNotInstalled(let status):
      return "Japanese → English translation isn't installed (\(status)). Add Japanese in System Settings → General → Language & Region → Translation Languages."
    }
  }
}

/// One continuous pass over the audio from some start time. Create a new one after a seek.
@available(macOS 26.4, *)
final class ISAAutoSubtitleEngine: @unchecked Sendable {
  /// 16 kHz mono Float32 – what the audio extractor produces.
  static let inputFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)!

  private let analyzer: SpeechAnalyzer
  private let transcriber: SpeechTranscriber
  private let analyzerFormat: AVAudioFormat
  private let converter: AVAudioConverter?
  private let translator: TranslationSession
  private var inputContinuation: AsyncStream<AnalyzerInput>.Continuation?
  private var tasks: [Task<Void, Never>] = []
  private var resultsTask: Task<Void, Never>?

  /// Everything that only needs checking once per app run (locale, model download, translation
  /// languages, audio format, translation session). Re-checking it on every seek cost seconds.
  private actor Shared {
    var locale: Locale?, translator: TranslationSession?, format: AVAudioFormat?
    func prepare() async throws -> (Locale, TranslationSession, AVAudioFormat) {
      if let locale, let translator, let format { return (locale, translator, format) }
      guard let loc = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "ja-JP")) else {
        throw ISAAutoSubtitleError.languageUnsupported
      }
      let probe = SpeechTranscriber(locale: loc, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange])
      if let request = try await AssetInventory.assetInstallationRequest(supporting: [probe]) {
        try await request.downloadAndInstall()
      }
      let ja = Locale.Language(identifier: "ja"), en = Locale.Language(identifier: "en")
      let status = await LanguageAvailability().status(from: ja, to: en)
      guard status == .installed else { throw ISAAutoSubtitleError.translationNotInstalled("\(status)") }
      let session = TranslationSession(installedSource: ja, target: en, preferredStrategy: .highFidelity)
      let fmt = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [probe]) ?? ISAAutoSubtitleEngine.inputFormat
      locale = loc; translator = session; format = fmt
      return (loc, session, fmt)
    }
  }
  private static let shared = Shared()

  /// Prepares an engine for one pass. The first call downloads Apple's Japanese speech model if
  /// needed; later calls only create a new transcriber/analyzer.
  static func make() async throws -> ISAAutoSubtitleEngine {
    let (locale, translator, format) = try await shared.prepare()
    let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [],
                                        attributeOptions: [.audioTimeRange])
    return ISAAutoSubtitleEngine(transcriber: transcriber, translator: translator, analyzerFormat: format)
  }

  private init(transcriber: SpeechTranscriber, translator: TranslationSession, analyzerFormat: AVAudioFormat) {
    self.transcriber = transcriber
    self.translator = translator
    self.analyzerFormat = analyzerFormat
    self.analyzer = SpeechAnalyzer(modules: [transcriber])
    self.converter = analyzerFormat == Self.inputFormat ? nil : AVAudioConverter(from: Self.inputFormat, to: analyzerFormat)
  }

  private var prepared = false

  /// Loads the speech model for this analyzer (the slow part of starting). Call ahead of time to
  /// keep a warm engine ready for the next seek.
  func prepare() async throws {
    guard !prepared else { return }
    try await analyzer.prepareToAnalyze(in: analyzerFormat)
    prepared = true
  }

  /// Keeps one prepared engine ready, so a seek doesn't wait for the model to load.
  private actor Spare {
    var engine: ISAAutoSubtitleEngine?
    func take() -> ISAAutoSubtitleEngine? { defer { engine = nil }; return engine }
    func put(_ e: ISAAutoSubtitleEngine) { engine = e }
    var isEmpty: Bool { engine == nil }
  }
  private static let spare = Spare()

  /// A ready-to-use engine: the prepared spare if there is one, otherwise a new one.
  /// Refills the spare in the background.
  static func takeReady() async throws -> ISAAutoSubtitleEngine {
    let engine: ISAAutoSubtitleEngine
    if let warm = await spare.take() { engine = warm } else { engine = try await make(); try await engine.prepare() }
    Task.detached(priority: .utility) {
      guard await spare.isEmpty, let next = try? await make(), (try? await next.prepare()) != nil else { return }
      await spare.put(next)
    }
    return engine
  }

  /// Starts analysing. `onCues` is called (on a background task) with each new batch of English cues.
  func start(onCues: @escaping @Sendable ([ISACue]) -> Void, onError: @escaping @Sendable (Error) -> Void) {
    let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
    inputContinuation = continuation
    let analyzer = self.analyzer, format = analyzerFormat, isPrepared = prepared
    tasks.append(Task {
      do {
        if !isPrepared { try await analyzer.prepareToAnalyze(in: format) }
        try await analyzer.start(inputSequence: stream)
      } catch { onError(error) }
    })
    let transcriber = self.transcriber, translator = self.translator
    resultsTask = Task {
      do {
        for try await result in transcriber.results {
          let sentences = Self.split(result.text)
          guard !sentences.isEmpty else { continue }
          let responses = try await translator.translations(from: sentences.map { .init(sourceText: $0.text) })
          let cues = zip(sentences, responses).compactMap { s, r -> ISACue? in
            let en = r.targetText.trimmingCharacters(in: .whitespacesAndNewlines)
            return en.isEmpty ? nil : ISACue(start: s.start, end: s.end, text: en, source: s.text)
          }
          if !cues.isEmpty { onCues(cues) }
        }
      } catch is CancellationError {
      } catch { onError(error) }
    }
    tasks.append(resultsTask!)
  }

  /// Feeds audio that starts at `startTime` seconds of the movie.
  private var nextFrame: Int64?

  func feed(samples: UnsafeBufferPointer<Float>, startTime: Double) {
    guard let pcm = AVAudioPCMBuffer(pcmFormat: Self.inputFormat, frameCapacity: AVAudioFrameCount(samples.count)) else { return }
    pcm.frameLength = AVAudioFrameCount(samples.count)
    pcm.floatChannelData![0].update(from: samples.baseAddress!, count: samples.count)
    let buffer: AVAudioPCMBuffer
    if let converter {
      let ratio = analyzerFormat.sampleRate / Self.inputFormat.sampleRate
      guard let out = AVAudioPCMBuffer(pcmFormat: analyzerFormat, frameCapacity: AVAudioFrameCount(Double(samples.count) * ratio) + 1024) else { return }
      var fed = false
      _ = converter.convert(to: out, error: nil) { _, status in
        if fed { status.pointee = .noDataNow; return nil }
        fed = true; status.pointee = .haveData; return pcm
      }
      buffer = out
    } else {
      buffer = pcm
    }
    // Timestamps in whole samples of the buffer actually fed, never before the previous buffer's end
    // (millisecond rounding or resampler output made them overlap by a fraction, which the analyzer rejects).
    let rate = buffer.format.sampleRate
    let first = max(Int64((startTime * rate).rounded()), nextFrame ?? .min)
    nextFrame = first + Int64(buffer.frameLength)
    inputContinuation?.yield(AnalyzerInput(buffer: buffer, bufferStartTime: CMTime(value: first, timescale: CMTimeScale(rate))))
  }

  /// No more audio for this pass: finish the last results and wait until they are translated.
  func finishInput() async {
    inputContinuation?.finish()
    try? await analyzer.finalizeAndFinishThroughEndOfInput()
    await resultsTask?.value
  }

  func cancel() async {
    inputContinuation?.finish()
    tasks.forEach { $0.cancel() }
    await analyzer.cancelAndFinishNow()
  }

  // MARK: - Splitting into subtitle-sized sentences

  struct Sentence { var start: Double; var end: Double; var text: String }

  /// Apple returns long results (several sentences, sometimes several speakers). Split them at
  /// sentence ends (。？！?!), and also at pauses > 0.6 s or when a line passes ~6 s / 32 characters,
  /// using the per-word time ranges.
  static func split(_ text: AttributedString) -> [Sentence] {
    var out: [Sentence] = []
    var current = "", start = -1.0, end = -1.0
    func flush() {
      let t = current.trimmingCharacters(in: .whitespacesAndNewlines)
      if !t.isEmpty, start >= 0 { out.append(Sentence(start: start, end: max(end, start + 0.6), text: t)) }
      current = ""; start = -1; end = -1
    }
    for run in text.runs {
      let piece = String(text[run.range].characters)
      let range = run.audioTimeRange
      if let range {
        let s = range.start.seconds, e = range.end.seconds
        if start >= 0, s - end > 0.6 { flush() }                    // pause between words
        if start < 0 { start = s }
        end = max(end, e)
      }
      current += piece
      let endsSentence = piece.last.map { "。？！?!".contains($0) } ?? false
      if endsSentence || (start >= 0 && (end - start > 6 || current.count > 32)) { flush() }
    }
    flush()
    return out
  }
}
