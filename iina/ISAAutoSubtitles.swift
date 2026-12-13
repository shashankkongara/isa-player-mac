//
//  ISAAutoSubtitles.swift
//  ISA Player
//
//  "Generate English Subtitles": transcribes and translates the whole video on device, showing
//  progress at the top of the window. Lines appear as soon as they are ready; at 100% the
//  subtitles are complete, so seeking anywhere has no delay. Results are cached per file.
//
//  Order of work: from the playhead to the end, then from the start back to the playhead.
//  A seek into a part that isn't done yet moves the work there first.
//  Local files are processed at full speed. Files on a network drive (e.g. ISA Mount) stay at
//  most `networkLead` seconds ahead of the playhead while playing, so playback keeps its
//  bandwidth; while paused they run at full speed.
//

import Cocoa

extension Preference.Key {
  /// Start generating automatically when the audio track is Japanese.
  static let isaAutoSubtitlesForJapanese = Preference.Key("isaAutoSubtitlesForJapanese")
}

/// Available engines. Only Apple for now; Whisper options can be added here later.
enum ISASubtitleEngineKind: String, CaseIterable {
  case apple
  var menuTitle: String {
    switch self { case .apple: return "Apple (fast)" }
  }
  var trackName: String {
    switch self { case .apple: return "English (Auto, Apple)" }
  }
}

/// Persisted transcript for one file and engine.
private struct ISAAutoTranscript: Codable {
  var cues: [ISACue] = []
  var covered: [[Double]] = []   // [start, end] ranges already transcribed
  var duration: Double = 0
  var complete = false
}

final class ISAAutoSubtitles {
  private let networkLead: Double = 240

  private unowned let player: PlayerCore
  private(set) var isRunning = false
  private(set) var engineKind: ISASubtitleEngineKind = .apple
  private var path: String?
  private var transcript = ISAAutoTranscript()
  private var sid: Int?
  private var jobTask: Task<Void, Never>?
  private var reader: ISAReaderBox?
  private let position = ISAAtomicDouble()   // movie time the job is processing
  private let playhead = ISAAtomicDouble()
  private let paused = ISAAtomicDouble()     // 1 = paused
  private var monitor: Timer?
  private var writeScheduled = false
  private var lastError: String?
  private var pill: ISAProgressPill?
  private var rateStart: (time: Date, covered: Double)?

  init(player: PlayerCore) { self.player = player }

  var isComplete: Bool { transcript.complete }

  // MARK: - Entry points

  /// Called when a file has loaded: show cached subtitles; start automatically if enabled.
  func fileLoaded() {
    cancel(showMessage: false)
    sid = nil
    guard let url = player.info.currentURL, url.isFileURL else { path = nil; return }
    path = url.path
    engineKind = .apple
    transcript = loadTranscript() ?? ISAAutoTranscript()
    // Saved subtitles are added to the track list; they show when the user turns subtitles on (V).
    if !transcript.cues.isEmpty { writeAndReload(select: ISATrackDefaults.subtitlesOff ? .never : .whenAdded) }
    let lang = (player.mpv.getString("current-tracks/audio/lang") ?? "").lowercased()
    if Preference.bool(for: .isaAutoSubtitlesForJapanese), !transcript.complete,
       lang == "ja" || lang == "jpn" || lang == "japanese" {
      generate(engine: .apple)
    }
  }

  /// Start (or resume) generating subtitles for the whole video.
  func generate(engine: ISASubtitleEngineKind) {
    isaAutoLog("generate \(engine.rawValue) url=\(player.info.currentURL?.path ?? "nil")")
    guard #available(macOS 26.4, *) else {
      player.sendOSD(.custom("Generating subtitles needs macOS 26.4 or later")); return
    }
    guard let url = player.info.currentURL, url.isFileURL else {
      player.sendOSD(.custom("Subtitles can only be generated for files")); return
    }
    if path != url.path || engine != engineKind {
      path = url.path; engineKind = engine; sid = nil
      transcript = loadTranscript() ?? ISAAutoTranscript()
    }
    if transcript.complete {
      writeAndReload(select: .always)
      player.sendOSD(.custom("English subtitles are ready"))
      return
    }
    cancel(showMessage: false)
    isRunning = true
    lastError = nil
    rateStart = nil
    if !transcript.cues.isEmpty { writeAndReload(select: .always) }
    showPill()
    let pos = max(0, player.mpv.getDouble(MPVProperty.timePos))
    playhead.value = pos
    startJob(anchor: pos)
    monitor = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
  }

  func cancel(showMessage: Bool = true) {
    monitor?.invalidate(); monitor = nil
    jobTask?.cancel(); jobTask = nil
    let wasRunning = isRunning
    isRunning = false
    if wasRunning { saveTranscript() }
    hidePill()
    if showMessage && wasRunning { player.sendOSD(.custom("Stopped generating subtitles")) }
  }

  /// "Clear Saved Subtitles": stop and forget the in-memory transcript (the files are being deleted).
  func forgetSaved() {
    cancel(showMessage: false)
    transcript = ISAAutoTranscript()
  }

  /// From the subtitle button / menu: cancel if running, otherwise generate.
  func toggle() { isRunning ? cancel() : generate(engine: .apple) }

  /// "script-message isa-autosubs generate apple" / "... cancel"
  func handleMessage(_ args: [String]) {
    isaAutoLog("message \(args)")
    switch args.first {
    case "generate": generate(engine: ISASubtitleEngineKind(rawValue: args.dropFirst().first ?? "apple") ?? .apple)
    case "cancel": cancel()
    case "clear-saved": ISASubtitleCache.clear()
    default: break
    }
  }

  // MARK: - Monitoring

  private func tick() {
    guard isRunning, player.info.state.active, player.info.currentURL?.path == path else { cancel(showMessage: false); return }
    let pos = player.mpv.getDouble(MPVProperty.timePos)
    playhead.value = pos
    paused.value = player.info.state == .paused ? 1 : 0
    // Seeked into a part that isn't done and isn't being worked on → work there first.
    if coveredRange(containing: pos) == nil, abs(pos - position.value) > 30 {
      isaAutoLog("seek to uncovered \(pos), job was at \(position.value)")
      startJob(anchor: pos)
    }
    updatePill()
  }

  // MARK: - The job

  private func startJob(anchor: Double) {
    guard let path, #available(macOS 26.4, *) else { return }
    if reader?.path != path { reader = ISAReaderBox(path: path, streamIndex: Int32(player.mpv.getInt("current-tracks/audio/ff-index"))) }
    let reader = self.reader!
    let position = self.position, playhead = self.playhead, paused = self.paused
    let lead = networkLead, network = Self.isNetworkFile(path)
    var done = transcript.covered.map { $0[0]...$0[1] }
    position.value = anchor
    let previous = jobTask
    previous?.cancel()
    jobTask = Task.detached(priority: .utility) { [weak self] in
      await previous?.value            // the reader must not be used by two jobs at once
      do {
        guard let extractor = reader.open() else {
          throw NSError(domain: "ISAAutoSubtitles", code: 1, userInfo: [NSLocalizedDescriptionKey: "Can't read the audio track"])
        }
        let duration = extractor.duration
        DispatchQueue.main.async { self?.setDuration(duration) }
        isaAutoLog("job start at \(anchor) of \(duration), network=\(network)")
        while !Task.isCancelled {
          guard let gap = Self.nextGap(done: done, duration: duration, anchor: anchor) else {
            DispatchQueue.main.async { self?.finished() }
            return
          }
          _ = extractor.seek(to: gap.lowerBound)
          let engine = try await ISAAutoSubtitleEngine.takeReady()
          engine.start(onCues: { cues in DispatchQueue.main.async { self?.add(cues) } },
                       onError: { error in DispatchQueue.main.async { self?.report(error) } })
          let stretchStart = gap.lowerBound
          var end = stretchStart
          // Continuous sample clock: only the first piece uses the decoded time; later pieces follow
          // on exactly (decoder/resampler timestamps can overlap by a few ms, which the analyzer rejects).
          var clock: Double? = nil
          while !Task.isCancelled, end < gap.upperBound {
            // Network file while playing: stay at most `lead` seconds ahead of the viewer.
            while !Task.isCancelled, network, paused.value == 0,
                  end >= playhead.value - 5, end - playhead.value > lead {
              try await Task.sleep(nanoseconds: 300_000_000)
            }
            var t = 0.0
            guard let data = extractor.readSeconds(5, startTime: &t) else { end = gap.upperBound; break }
            let start = clock ?? t
            data.withUnsafeBytes { engine.feed(samples: $0.bindMemory(to: Float.self), startTime: start) }
            end = start + Double(data.count / MemoryLayout<Float>.size) / 16_000
            clock = end
            position.value = end
            let range = stretchStart...max(stretchStart, end)
            done = Self.merge(done + [range])
            DispatchQueue.main.async { self?.markCovered(range) }
          }
          if Task.isCancelled { await engine.cancel(); break }
          await engine.finishInput()
        }
      } catch is CancellationError {
      } catch {
        DispatchQueue.main.async { self?.report(error) }
      }
    }
  }

  /// Next part to transcribe: the first gap at/after `anchor`, else the first gap before it.
  static func nextGap(done: [ClosedRange<Double>], duration: Double, anchor: Double) -> ClosedRange<Double>? {
    guard duration > 0 else { return nil }
    var gaps: [ClosedRange<Double>] = []
    var cursor = 0.0
    for r in merge(done) {
      if r.lowerBound > cursor + 1 { gaps.append(cursor...r.lowerBound) }
      cursor = max(cursor, r.upperBound)
    }
    if duration > cursor + 1 { gaps.append(cursor...duration) }
    if let g = gaps.first(where: { $0.upperBound > anchor + 1 }) {
      return max(g.lowerBound, min(anchor - 1, g.upperBound - 1))...g.upperBound
    }
    return gaps.first
  }

  static func merge(_ ranges: [ClosedRange<Double>]) -> [ClosedRange<Double>] {
    var merged: [ClosedRange<Double>] = []
    for r in ranges.sorted(by: { $0.lowerBound < $1.lowerBound }) {
      if let last = merged.last, r.lowerBound <= last.upperBound + 1 {
        merged[merged.count - 1] = last.lowerBound...max(last.upperBound, r.upperBound)
      } else { merged.append(r) }
    }
    return merged
  }

  private static func isNetworkFile(_ path: String) -> Bool {
    var fs = statfs()
    guard statfs(path, &fs) == 0 else { return false }
    let type = withUnsafeBytes(of: fs.f_fstypename) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
    return !["apfs", "hfs"].contains(type)
  }

  private func setDuration(_ d: Double) {
    if d > 0 { transcript.duration = d }
  }

  private func finished() {
    guard isRunning else { return }
    if let lastError {
      // Don't call it complete if the engine failed along the way.
      isaAutoLog("finished with error: \(lastError)")
      cancel(showMessage: false)
      player.sendOSD(.custom("Subtitles stopped: \(lastError)"))
      return
    }
    transcript.complete = true
    isaAutoLog("complete: \(transcript.cues.count) cues")
    monitor?.invalidate(); monitor = nil
    isRunning = false
    jobTask = nil
    writeAndReload()
    saveTranscript()
    pill?.showDone("English subtitles ready · \(transcript.cues.count) lines")
    DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
      if self?.isRunning == false { self?.hidePill() }
    }
  }

  // MARK: - Cues

  private func add(_ cues: [ISACue]) {
    guard path != nil else { return }
    for cue in cues where !transcript.cues.contains(where: { abs($0.start - cue.start) < 0.05 && $0.source == cue.source }) {
      transcript.cues.append(cue)
    }
    transcript.cues.sort { $0.start < $1.start }
    // Lines about to be spoken go out at once; the rest is batched.
    let now = playhead.value
    let urgent = sid == nil || cues.contains { $0.start >= now - 5 && $0.start <= now + 20 }
    scheduleWrite(immediately: urgent)
  }

  private func markCovered(_ range: ClosedRange<Double>) {
    transcript.covered = Self.merge(transcript.covered.map { $0[0]...$0[1] } + [range]).map { [$0.lowerBound, $0.upperBound] }
  }

  private func coveredRange(containing t: Double) -> ClosedRange<Double>? {
    transcript.covered.map { $0[0]...$0[1] }.first { $0.contains(t) }
  }

  private var coveredSeconds: Double {
    transcript.covered.reduce(0) { $0 + max(0, $1[1] - $1[0]) }
  }

  private func report(_ error: Error) {
    let message = error.localizedDescription
    guard message != lastError else { return }
    lastError = message
    isaAutoLog("error: \(message)")
    player.sendOSD(.custom("Subtitles: \(message)"))
  }

  // MARK: - Progress indicator

  private func showPill() {
    guard let content = player.mainWindow.window?.contentView else { return }
    if pill == nil {
      let p = ISAProgressPill { [weak self] in self?.cancel() }
      p.translatesAutoresizingMaskIntoConstraints = false
      content.addSubview(p)
      NSLayoutConstraint.activate([
        p.centerXAnchor.constraint(equalTo: content.centerXAnchor),
        p.topAnchor.constraint(equalTo: content.topAnchor, constant: 34),
      ])
      pill = p
    }
    updatePill()
  }

  private func hidePill() {
    pill?.removeFromSuperview()
    pill = nil
  }

  private func updatePill() {
    guard let pill else { return }
    let duration = transcript.duration
    guard duration > 0 else { pill.setText("Generating English subtitles…"); return }
    let covered = min(coveredSeconds, duration)
    let percent = Int((covered / duration * 100).rounded(.down))
    var text = "Generating English subtitles · \(percent)%"
    if let start = rateStart {
      let elapsed = Date().timeIntervalSince(start.time)
      let rate = (covered - start.covered) / max(elapsed, 0.001)   // movie seconds per second
      if elapsed > 3, rate > 0 {
        let left = Int((duration - covered) / rate)
        text += left >= 60 ? " · \(left / 60) min \(left % 60) s left" : " · \(left) s left"
      }
    } else {
      rateStart = (Date(), covered)
    }
    pill.setText(text)
  }

  // MARK: - Subtitle file

  private func scheduleWrite(immediately: Bool) {
    if writeScheduled && !immediately { return }
    writeScheduled = true
    DispatchQueue.main.asyncAfter(deadline: .now() + (immediately ? 0 : 1.5)) { [weak self] in
      guard let self else { return }
      self.writeScheduled = false
      self.writeAndReload()
    }
  }

  private enum SelectTrack { case never, whenAdded, always }

  /// `select`: `.always` when the user asked for subtitles, `.never` when a file opens (subtitles
  /// stay off until V), `.whenAdded` for the periodic writes while generating.
  private func writeAndReload(select: SelectTrack = .whenAdded) {
    guard let file = srtURL else { return }
    try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    let text = transcript.cues.enumerated().map { i, c in
      "\(i + 1)\n\(Self.ts(c.start)) --> \(Self.ts(c.end))\n\(c.text)\n"
    }.joined(separator: "\n")
    do { try text.write(to: file, atomically: true, encoding: .utf8) } catch { report(error); return }
    if let sid, trackID(for: file.path) == sid {
      player.mpv.command(.subReload, args: [String(sid)], checkError: false)
      if select == .always { _ = player.mpv.setString("sid", String(sid)) }
    } else {
      player.mpv.command(.subAdd, args: [file.path, "auto", engineKind.trackName, "eng"], checkError: false)
      sid = trackID(for: file.path)
      if select != .never, let sid { _ = player.mpv.setString("sid", String(sid)) }
    }
    saveTranscript()
  }

  /// mpv track id of the external subtitle file at `path`, read straight from mpv's track list.
  private func trackID(for path: String) -> Int? {
    let count = player.mpv.getInt("track-list/count")
    for i in stride(from: count - 1, through: 0, by: -1)
    where player.mpv.getString("track-list/\(i)/external-filename") == path {
      return player.mpv.getInt("track-list/\(i)/id")
    }
    return nil
  }

  private static func ts(_ t: Double) -> String {
    let ms = Int((max(t, 0) * 1000).rounded())
    return String(format: "%02d:%02d:%02d,%03d", ms / 3_600_000, ms / 60_000 % 60, ms / 1000 % 60, ms % 1000)
  }

  // MARK: - Cache

  private var cacheDir: URL? {
    guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
    let dir = caches.appendingPathComponent(Bundle.main.bundleIdentifier ?? "com.isaplayer.app", isDirectory: true)
      .appendingPathComponent("auto-subtitles", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }

  /// One folder per video and engine. Key: file name + size (stable across ISA Mount remounts).
  private var videoDir: URL? {
    guard let path, let base = cacheDir else { return nil }
    let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? 0
    let name = (path as NSString).lastPathComponent
    let safe = name.replacingOccurrences(of: "[^A-Za-z0-9._-]", with: "_", options: .regularExpression)
    // Not created here: only when there is something to save (opening a video must not leave folders).
    return base.appendingPathComponent("\(safe.prefix(120))-\(size)", isDirectory: true)
      .appendingPathComponent(engineKind.rawValue, isDirectory: true)
  }

  /// The file name doubles as the track name mpv shows after a reload.
  private var srtURL: URL? { videoDir?.appendingPathComponent("\(engineKind.trackName).srt") }
  private var jsonURL: URL? { videoDir?.appendingPathComponent("transcript.json") }

  private func loadTranscript() -> ISAAutoTranscript? {
    guard let url = jsonURL, let data = try? Data(contentsOf: url) else { return nil }
    return try? JSONDecoder().decode(ISAAutoTranscript.self, from: data)
  }

  private func saveTranscript() {
    guard let url = jsonURL, let data = try? JSONEncoder().encode(transcript) else { return }
    guard !transcript.cues.isEmpty || !transcript.covered.isEmpty else { return }
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? data.write(to: url, options: .atomic)
  }
}

// MARK: - Progress pill

/// Small rounded indicator at the top of the player window: spinner, text, Cancel.
final class ISAProgressPill: NSVisualEffectView {
  private let label = NSTextField(labelWithString: "")
  private let button: NSButton
  private let spinner = NSProgressIndicator()
  private let onCancel: () -> Void

  init(onCancel: @escaping () -> Void) {
    self.onCancel = onCancel
    button = NSButton(title: "Cancel", target: nil, action: nil)
    super.init(frame: .zero)
    material = .hudWindow
    blendingMode = .withinWindow
    state = .active
    appearance = NSAppearance(named: .darkAqua)
    wantsLayer = true
    layer?.cornerRadius = 15
    layer?.masksToBounds = true
    label.font = .systemFont(ofSize: 13, weight: .medium)
    label.textColor = .white
    button.bezelStyle = .inline
    button.controlSize = .small
    button.target = self
    button.action = #selector(cancelClicked)
    spinner.style = .spinning
    spinner.controlSize = .small
    spinner.startAnimation(nil)
    let stack = NSStackView(views: [spinner, label, button])
    stack.spacing = 10
    stack.edgeInsets = NSEdgeInsets(top: 6, left: 14, bottom: 6, right: 10)
    stack.translatesAutoresizingMaskIntoConstraints = false
    addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: leadingAnchor), stack.trailingAnchor.constraint(equalTo: trailingAnchor),
      stack.topAnchor.constraint(equalTo: topAnchor), stack.bottomAnchor.constraint(equalTo: bottomAnchor),
      heightAnchor.constraint(equalToConstant: 30),
    ])
  }

  required init?(coder: NSCoder) { fatalError() }

  func setText(_ text: String) { label.stringValue = text }

  func showDone(_ text: String) {
    label.stringValue = "✓  " + text
    button.isHidden = true
    spinner.stopAnimation(nil)
    spinner.isHidden = true
  }

  @objc private func cancelClicked() { onCancel() }
}

/// Keeps one audio reader open per file (opening a file on a network drive is slow).
/// Only used by one job at a time.
final class ISAReaderBox: @unchecked Sendable {
  let path: String
  private let streamIndex: Int32
  private var extractor: ISAAudioExtractor?
  init(path: String, streamIndex: Int32) { self.path = path; self.streamIndex = streamIndex }
  func open() -> ISAAudioExtractor? {
    if extractor == nil { extractor = ISAAudioExtractor(path: path, streamIndex: streamIndex) }
    return extractor
  }
}

/// Diagnostics: timestamps of each step, appended to /tmp/isa-autosubs.log.
func isaAutoLog(_ message: String) {
  let line = String(format: "%.3f ", Date().timeIntervalSince1970) + message + "\n"
  if let h = FileHandle(forWritingAtPath: "/tmp/isa-autosubs.log") {
    h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close()
  } else {
    try? line.write(toFile: "/tmp/isa-autosubs.log", atomically: true, encoding: .utf8)
  }
}

/// A Double shared between the main thread and the transcription task.
final class ISAAtomicDouble: @unchecked Sendable {
  private let lock = NSLock()
  private var _value = 0.0
  var value: Double {
    get { lock.lock(); defer { lock.unlock() }; return _value }
    set { lock.lock(); _value = newValue; lock.unlock() }
  }
}

// MARK: - Menu items

extension ISAMenuActions {
  /// Subtitles menu: "Generate English Subtitles ▸ Apple (fast) / Stop / Start automatically…"
  static let generateMenuItem: NSMenuItem = {
    let item = NSMenuItem(title: "Generate English Subtitles", action: nil, keyEquivalent: "")
    let menu = NSMenu()
    for kind in ISASubtitleEngineKind.allCases {
      let engineItem = NSMenuItem(title: kind.menuTitle, action: #selector(generateSubtitles(_:)), keyEquivalent: "")
      engineItem.target = shared
      engineItem.representedObject = kind.rawValue
      menu.addItem(engineItem)
    }
    menu.addItem(.separator())
    menu.addItem(cancelGenerationItem)
    menu.addItem(autoSubtitlesJapaneseItem)
    item.submenu = menu
    return item
  }()

  static let cancelGenerationItem: NSMenuItem = {
    let item = NSMenuItem(title: "Stop Generating", action: #selector(cancelGenerating(_:)), keyEquivalent: "")
    item.target = shared
    return item
  }()

  static let autoSubtitlesJapaneseItem: NSMenuItem = {
    let item = NSMenuItem(title: "Start Automatically for Japanese Audio", action: #selector(toggleAutoSubtitlesForJapanese(_:)), keyEquivalent: "")
    item.target = shared
    return item
  }()

  static let subtitleCatItem: NSMenuItem = {
    let item = NSMenuItem(title: "Get English Subtitles from Subtitlecat", action: #selector(searchSubtitleCat(_:)), keyEquivalent: "")
    item.target = shared
    return item
  }()

  static let clearSavedItem: NSMenuItem = {
    let item = NSMenuItem(title: "Clear Saved Subtitles", action: #selector(clearSavedSubtitles(_:)), keyEquivalent: "")
    item.target = shared
    return item
  }()

  static let subtitleStyleItem: NSMenuItem = {
    let item = NSMenuItem(title: "Subtitle Style…", action: #selector(showSubtitleStyle(_:)), keyEquivalent: "")
    item.target = shared
    return item
  }()

  @objc func showSubtitleStyle(_ sender: NSMenuItem) {
    ISASubtitleStylePanel.shared.show()
  }

  static func installAutoSubtitles(in subMenu: NSMenu) {
    subMenu.insertItem(NSMenuItem.separator(), at: 0)
    subMenu.insertItem(subtitleStyleItem, at: 0)
    subMenu.insertItem(NSMenuItem.separator(), at: 0)
    subMenu.insertItem(clearSavedItem, at: 0)
    subMenu.insertItem(subtitleCatItem, at: 0)
    subMenu.insertItem(generateMenuItem, at: 0)
  }

  @objc func clearSavedSubtitles(_ sender: NSMenuItem) {
    ISASubtitleCache.clear()
  }

  @objc func searchSubtitleCat(_ sender: NSMenuItem) {
    PlayerCore.active.isaSubtitleCat.search()
  }

  static func updateAutoSubtitlesStates() {
    let auto = PlayerCore.active.isaAutoSubtitles
    for item in generateMenuItem.submenu?.items ?? [] where item.action == #selector(generateSubtitles(_:)) {
      item.state = auto.isComplete && auto.engineKind.rawValue == item.representedObject as? String ? .on : .off
    }
    cancelGenerationItem.isHidden = !auto.isRunning
    clearSavedItem.title = ISASubtitleCache.menuTitle
    autoSubtitlesJapaneseItem.state = Preference.bool(for: .isaAutoSubtitlesForJapanese) ? .on : .off
  }

  @objc func generateSubtitles(_ sender: NSMenuItem) {
    let kind = ISASubtitleEngineKind(rawValue: sender.representedObject as? String ?? "") ?? .apple
    PlayerCore.active.isaAutoSubtitles.generate(engine: kind)
  }

  @objc func cancelGenerating(_ sender: NSMenuItem) {
    PlayerCore.active.isaAutoSubtitles.cancel()
  }

  @objc func toggleAutoSubtitlesForJapanese(_ sender: NSMenuItem) {
    Preference.set(!Preference.bool(for: .isaAutoSubtitlesForJapanese), for: .isaAutoSubtitlesForJapanese)
  }
}
