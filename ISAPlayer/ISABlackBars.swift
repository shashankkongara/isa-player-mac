//
//  ISABlackBars.swift
//  ISA Player
//
//  "Remove black bars": crops the black bars baked into the video and zooms the picture so it
//  fills whichever screen the window is on.
//
//  Both steps happen at render time through mpv properties, so hardware decoding stays on:
//  - `video-crop` cuts away the bars found by `ISABlackBarDetector`.
//  - `panscan` (0...1) zooms the cropped picture until it covers the window. mpv computes this
//    against the current window size, so it adapts on its own to a laptop or external display
//    and when the window moves between them.
//

import Cocoa

extension Preference.Key {
  /// Fill the screen for every file as soon as it loads. Off unless turned on again: on the
  /// user's word (14 Dec 2026) a file always opens as it is, so the old setting
  /// ("isaAutoRemoveBlackBars", which was on for him) is no longer read.
  static let isaAutoRemoveBlackBars = Preference.Key("isaFillScreenOnOpen")
}

/// Black bar state for one player window.
final class ISABlackBarState {
  /// The user wants bars removed. Stays on for the next files in the playlist until turned off.
  var enabled = false
  /// Bumped on every change so a slow detection for an old request is ignored.
  var generation = 0
  /// Detection results per file path; `nil` value means "detected, no usable result".
  var cache: [String: ISABlackBarResult?] = [:]
  /// Detections running now, and who waits for each.
  var waiting: [String: [(ISABlackBarResult?) -> Void]] = [:]
  /// Background check for the file that just opened (cancelled when another file opens).
  var prefetch: DispatchWorkItem?
  /// Fill screen: where the picture is (0 = normal, 1 = filled), where it is going, and the
  /// animation moving it (see ISAFillScreen.swift).
  var fill = ISAFillState()
}

private let detectionQueue = DispatchQueue(label: "com.isaplayer.blackbars", qos: .userInitiated)
/// Background checks after a file opens: low priority, two decoding threads.
private let prefetchQueue = DispatchQueue(label: "com.isaplayer.blackbars.prefetch", qos: .utility)

/// Black bar results kept between runs (a film's bars never change), keyed by path, size and date.
enum ISABlackBarDiskCache {
  private static let lock = NSLock()
  private static var memory: [String: [Int]]?
  private static var url: URL {
    let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
      .appendingPathComponent(Bundle.main.bundleIdentifier ?? "com.isaplayer.app")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    // The number goes up when the detector's answers change, so older ones are measured again.
    // (2, 24 Dec 2026: a full-frame card at the start or end no longer hides a film's bars.)
    try? FileManager.default.removeItem(at: dir.appendingPathComponent("blackbars.json"))
    return dir.appendingPathComponent("blackbars-2.json")
  }

  static func key(_ path: String) -> String? {
    guard let a = try? FileManager.default.attributesOfItem(atPath: path),
          let size = a[.size] as? NSNumber, let date = a[.modificationDate] as? Date else { return nil }
    return "\(path)|\(size.int64Value)|\(Int(date.timeIntervalSince1970))"
  }

  private static func load() -> [String: [Int]] {
    if let memory { return memory }
    let m = (try? JSONDecoder().decode([String: [Int]].self, from: Data(contentsOf: url))) ?? [:]
    memory = m
    return m
  }

  /// `.some(nil)`: checked before, no usable result.
  static func get(_ path: String) -> ISABlackBarResult?? {
    guard let k = key(path) else { return nil }
    lock.lock(); defer { lock.unlock() }
    guard let v = load()[k] else { return nil }
    guard v.count == 7 else { return .some(nil) }
    let r = ISABlackBarResult()
    r.x = Int32(v[0]); r.y = Int32(v[1]); r.width = Int32(v[2]); r.height = Int32(v[3])
    r.frameWidth = Int32(v[4]); r.frameHeight = Int32(v[5]); r.samplesUsed = Int32(v[6])
    return .some(r)
  }

  static func set(_ path: String, _ r: ISABlackBarResult?) {
    guard let k = key(path) else { return }
    lock.lock(); defer { lock.unlock() }
    var m = load()
    m[k] = r.map { [Int($0.x), Int($0.y), Int($0.width), Int($0.height), Int($0.frameWidth), Int($0.frameHeight), Int($0.samplesUsed)] } ?? []
    if m.count > 3000 { m = Dictionary(uniqueKeysWithValues: m.suffix(2000)) }
    memory = m
    if let data = try? JSONEncoder().encode(m) { try? data.write(to: url, options: .atomic) }
  }
}

extension PlayerCore {

  var isBlackBarRemovalOn: Bool { info.isaBlackBars.enabled }

  func toggleBlackBars() {
    setBlackBarRemoval(!info.isaBlackBars.enabled)
  }

  func setBlackBarRemoval(_ enabled: Bool, showOSD: Bool = true) {
    let state = info.isaBlackBars
    state.enabled = enabled
    state.generation += 1
    isaFill(enabled, animated: showOSD)
    if enabled { isaRefineFillRect() }
    if showOSD { sendOSD(.custom(enabled ? "Fill screen: On" : "Fill screen: Off")) }
    mainWindow.isaUpdateBlackBarsButton()
  }

  /// Called when a new file has loaded.
  func isaBlackBarsFileLoaded() {
    isaTuneVideoSync()
    isaApplyBlackBarsOnLoad()
    isaPrefetchBlackBars()
  }

  /// Find the bars in the background soon after a file opens, so pressing B can start the zoom at
  /// once. A film's bars never change, so the answer is also kept on disk for next time.
  private func isaPrefetchBlackBars() {
    let state = info.isaBlackBars
    state.prefetch?.cancel()
    state.prefetch = nil
    guard let url = info.currentURL, url.isFileURL, !info.isNetworkResource,
          UserDefaults.standard.object(forKey: "isaBlackBarsPrefetch") as? Bool ?? true else { return }
    let path = url.path
    guard state.cache[path] == nil, state.waiting[path] == nil else { return }
    if let known = ISABlackBarDiskCache.get(path) { state.cache[path] = known; return }
    // Give the file a few seconds to start playing (and a streamed file to fill its buffer) first.
    let delay = UserDefaults.standard.object(forKey: "isaBlackBarsPrefetchDelay") as? Double ?? 2
    let work = DispatchWorkItem { [weak self] in
      guard let self, self.info.currentURL?.path == path, state.cache[path] == nil else { return }
      self.isaDetectBlackBars(path: path, background: true) { _ in }
    }
    state.prefetch = work
    DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
  }

  /// Detect once per file; callers that ask while it runs wait for the same answer (main thread).
  private func isaDetectBlackBars(path: String, background: Bool, done: @escaping (ISABlackBarResult?) -> Void) {
    let state = info.isaBlackBars
    if let cached = state.cache[path] { done(cached); return }
    if state.waiting[path] != nil { state.waiting[path]!.append(done); return }
    state.waiting[path] = [done]
    let name = (path as NSString).lastPathComponent
    (background ? prefetchQueue : detectionQueue).async { [weak self] in
      let started = Date()
      let result = ISABlackBarDetector.detect(inFile: path, samples: 9, threads: background ? 2 : 0)
      let elapsed = String(format: "%.2f", Date().timeIntervalSince(started))
      ISABlackBarDiskCache.set(path, result)
      DispatchQueue.main.async {
        self?.log("Black bar detection (\(background ? "background" : "on request")) for \(name) took \(elapsed)s: \(result?.description ?? "no result")")
        state.cache.updateValue(result, forKey: path)
        let callbacks = state.waiting.removeValue(forKey: path) ?? []
        callbacks.forEach { $0(result) }
      }
    }
  }

  /// Pick the frame timing mode that measured smoothest for this file's frame rate.
  ///
  /// High frame rate video (50/60 fps) is timed to the display refresh (`display-resample`), which
  /// removes the periodic dropped frame when a 60 fps video meets a display running at nearly but
  /// not exactly 60 Hz. Film rates (24/25/30 fps) stay on the audio clock, which measured smoother
  /// for them, notably while the window animates into full screen.
  private func isaTuneVideoSync() {
    let fps = mpv.getDouble(MPVProperty.containerFps)
    let mode = fps > 40 ? "display-resample" : "audio"
    _ = mpv.setString(MPVOption.VideoSync.videoSync, mode)
    log("ISA Player: video-sync=\(mode) for \(fps) fps")
  }

  private func isaApplyBlackBarsOnLoad() {
    let state = info.isaBlackBars
    // A new file starts at the normal picture; nothing of the last one's zoom is kept.
    isaFillReset()
    if !state.enabled && Preference.bool(for: .isaAutoRemoveBlackBars) {
      state.enabled = true
    }
    if state.enabled {
      state.generation += 1
      isaFill(true, animated: false)
      isaRefineFillRect()
    }
    mainWindow.isaUpdateBlackBarsButton()
  }

  /// "A" key (script-message isa-cycle-audio): next audio track, wrapping around, never "off"
  /// (mpv's own `cycle audio` includes off). The usual track OSD shows the new track.
  func isaCycleAudio() {
    let tracks = info.audioTracks.sorted { $0.id < $1.id }
    guard !tracks.isEmpty else { sendOSD(.custom("No audio tracks")); return }
    // mpv's own value: `info.aid` follows it only after mpv reports the change (on a 4K film that
    // can take over half a second), so quick presses kept flipping between the same two tracks.
    let current = mpv.getInt(MPVOption.TrackSelection.aid)
    let i = tracks.firstIndex { $0.id == current } ?? -1
    setTrack(tracks[(i + 1) % tracks.count].id, forType: .audio)
  }

  /// "V" key (script-message isa-cycle-sub): next subtitle track, then off, then the first again.
  /// Makes subtitles visible (an earlier V / Ctrl+V may have hidden them) and redraws the paused
  /// frame, so the new track's line appears at once instead of after pressing play.
  func isaCycleSubtitles() {
    let tracks = info.subTracks.sorted { $0.id < $1.id }
    guard !tracks.isEmpty else { sendOSD(.custom("No subtitle tracks")); return }
    let current = mpv.getInt(MPVOption.TrackSelection.sid)
    let i = tracks.firstIndex { $0.id == current } ?? -1
    let next = i + 1 < tracks.count ? tracks[i + 1].id : 0     // 0 = off
    if next != 0 && !mpv.getFlag(MPVOption.Subtitles.subVisibility) {
      mpv.setFlag(MPVOption.Subtitles.subVisibility, true)
    }
    setTrack(next, forType: .sub)
    isaRedrawBlendedSubtitles()
  }

  /// The picture's real area inside the frame (baked-in bars left out) for the playing file, if
  /// it has been measured; nil means "not known yet" (the whole frame is used meanwhile).
  func isaKnownPictureRect() -> ISABlackBarResult?? {
    guard let url = info.currentURL else { return .some(nil) }
    guard url.isFileURL, !info.isNetworkResource else { return .some(nil) }
    let state = info.isaBlackBars
    if state.cache[url.path] == nil, let known = ISABlackBarDiskCache.get(url.path) { state.cache[url.path] = known }
    return state.cache[url.path]
  }

  /// Filling before the picture's area was measured uses the whole frame. Measure now (at full
  /// speed) and, if the bars change the answer, glide once more to the right size.
  func isaRefineFillRect() {
    guard let url = info.currentURL, url.isFileURL, !info.isNetworkResource else { return }
    if case .some = isaKnownPictureRect() { return }
    let path = url.path, state = info.isaBlackBars, generation = state.generation
    state.prefetch?.cancel()
    isaDetectBlackBars(path: path, background: false) { [weak self] _ in
      guard let self, state.generation == generation, state.enabled, self.info.currentURL?.path == path else { return }
      self.isaFillRetarget()
    }
  }

  /// Subtitles are blended into the video frame (see MPVController). While paused, mpv reuses the
  /// frame with the subtitle it already drew; a zero-length exact seek draws it again at once.
  func isaRedrawBlendedSubtitles() {
    guard info.state.active, mpv.getFlag(MPVOption.PlaybackControl.pause) else { return }
    _ = mpv.command(rawString: "seek 0 relative+exact")
  }

  static func isaZoomLog(_ line: String) {
    guard let path = UserDefaults.standard.string(forKey: "isaZoomLog") else { return }
    let text = String(format: "%.3f ", CACurrentMediaTime()) + line + "\n"
    if let h = FileHandle(forWritingAtPath: path) { h.seekToEndOfFile(); h.write(text.data(using: .utf8)!); h.closeFile() }
    else { try? text.write(toFile: path, atomically: false, encoding: .utf8) }
  }
}

// MARK: - Control bar buttons

extension MainWindowController {

  func isaUpdateBlackBarsButton() {
    isaControlBar?.refresh()
    let type = Preference.ToolBarButton.blackBars
    guard let button = oscToolbarView.subviews.compactMap({ $0 as? NSButton })
      .first(where: { $0.tag == type.rawValue }) else { return }
    button.image = player.isBlackBarRemovalOn ? type.alternateImage() : type.image()
  }

  /// Pop-up menu listing the audio tracks, opened from the control bar's audio button.
  func showAudioChooseMenu(forView view: NSView) {
    let menu = NSMenu()
    menu.autoenablesItems = false
    let tracks = player.info.audioTracks
    if tracks.isEmpty {
      menu.addItem(withTitle: "No audio tracks", enabled: false)
    } else {
      menu.addItem(withTitle: NSLocalizedString("track.none", comment: "<None>"),
                   action: #selector(isaChosenAudioFromMenu(_:)), target: self,
                   stateOn: player.info.aid == 0)
      for track in tracks {
        menu.addItem(withTitle: track.readableTitle,
                     action: #selector(isaChosenAudioFromMenu(_:)), target: self,
                     obj: track, stateOn: track.id == player.info.aid)
      }
    }
    NSMenu.popUpContextMenu(menu, with: NSApp.currentEvent!, for: view)
  }

  @objc func isaChosenAudioFromMenu(_ sender: NSMenuItem) {
    if let track = sender.representedObject as? MPVTrack {
      player.setTrack(track.id, forType: .audio)
    } else {
      player.setTrack(0, forType: .audio)
    }
  }

  /// Adds "Search Subtitles Online…" to the subtitle button's pop-up menu.
  func isaAddOnlineSearch(to menu: NSMenu) {
    menu.addItem(NSMenuItem.separator())
    let item = NSMenuItem(title: "Search Subtitles Online…",
                          action: #selector(isaSearchSubtitlesOnline(_:)), keyEquivalent: "")
    item.target = self
    menu.addItem(item)
    let style = NSMenuItem(title: "Subtitle Style…", action: #selector(isaShowSubtitleStyle(_:)), keyEquivalent: "")
    style.target = self
    menu.addItem(style)
    let cat = NSMenuItem(title: "Get English Subtitles from Subtitlecat",
                         action: #selector(isaSubtitleCat(_:)), keyEquivalent: "")
    cat.target = self
    menu.addItem(cat)
    let generating = player.isaAutoSubtitles.isRunning
    let auto = NSMenuItem(title: generating ? "Stop Generating Subtitles" : "Generate English Subtitles (Apple)",
                          action: #selector(isaToggleAutoSubtitles(_:)), keyEquivalent: "")
    auto.target = self
    menu.addItem(auto)
  }

  @objc func isaShowSubtitleStyle(_ sender: NSMenuItem) {
    ISASubtitleStylePanel.shared.show()
  }

  @objc func isaSubtitleCat(_ sender: NSMenuItem) {
    player.isaSubtitleCat.search()
  }

  @objc func isaToggleAutoSubtitles(_ sender: NSMenuItem) {
    player.isaAutoSubtitles.toggle()
  }

  @objc func isaSearchSubtitlesOnline(_ sender: NSMenuItem) {
    menuActionHandler.menuFindOnlineSub(.dummy)
  }
}

// MARK: - Main menu

/// Handles the ISA Player items added to the Video menu.
final class ISAMenuActions: NSObject, NSMenuItemValidation {
  static let shared = ISAMenuActions()

  static let removeBlackBarsItem: NSMenuItem = {
    let item = NSMenuItem(title: "Fill Screen", action: #selector(toggleBlackBars(_:)), keyEquivalent: "")
    item.target = shared
    return item
  }()

  static let autoItem: NSMenuItem = {
    let item = NSMenuItem(title: "Fill Screen Automatically",
                          action: #selector(toggleAuto(_:)), keyEquivalent: "")
    item.target = shared
    item.indentationLevel = 1
    return item
  }()

  /// Insert the items into the Video menu, right after the Crop submenu.
  static func install(in videoMenu: NSMenu, after cropMenu: NSMenu) {
    let cropIndex = videoMenu.items.firstIndex { $0.submenu === cropMenu } ?? (videoMenu.items.count - 1)
    var index = cropIndex + 1
    for item in [NSMenuItem.separator(), removeBlackBarsItem, autoItem, NSMenuItem.separator()] {
      videoMenu.insertItem(item, at: index)
      index += 1
    }
  }

  /// ISA Player > Character Theme, under Settings.
  static func installThemes(in appMenu: NSMenu) {
    guard let at = appMenu.items.firstIndex(where: { $0.keyEquivalent == "," }) else { return }
    let menu = NSMenu(title: "Character Theme")
    for (i, c) in ISACharacter.choices.enumerated() {
      let item = NSMenuItem(title: c?.name ?? "No Theme", action: #selector(chooseTheme(_:)), keyEquivalent: "")
      item.tag = i
      item.target = shared
      menu.addItem(item)
    }
    menu.addItem(.separator())
    let next = NSMenuItem(title: "Next Theme", action: #selector(nextTheme(_:)), keyEquivalent: "t")
    next.keyEquivalentModifierMask = [.command, .option]
    let page = NSMenuItem(title: "Customise Themes…", action: #selector(customiseThemes(_:)), keyEquivalent: "")
    for item in [next, page] { item.target = shared; menu.addItem(item) }
    let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
    item.image = NSImage(systemSymbolName: "flame", accessibilityDescription: nil)
    item.submenu = menu
    appMenu.insertItem(item, at: at + 1)
  }

  private static let themes = ISACharacter.choices
  @objc func chooseTheme(_ sender: NSMenuItem) { ISATheme.character = Self.themes[sender.tag] }
  @objc func nextTheme(_ sender: NSMenuItem) {
    let i = Self.themes.firstIndex(of: ISATheme.character) ?? 0
    ISATheme.character = Self.themes[(i + 1) % Self.themes.count]
  }
  @objc func customiseThemes(_ sender: NSMenuItem) { SettingsPageTheme.open() }

  static func updateStates() {
    removeBlackBarsItem.state = PlayerCore.active.isBlackBarRemovalOn ? .on : .off
    autoItem.state = Preference.bool(for: .isaAutoRemoveBlackBars) ? .on : .off
  }

  func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    if menuItem === ISAMenuActions.removeBlackBarsItem {
      return PlayerCore.active.info.state.active
    }
    if menuItem.action == #selector(chooseTheme(_:)) { menuItem.state = Self.themes[menuItem.tag] == ISATheme.character ? .on : .off }
    return true
  }

  @objc func toggleBlackBars(_ sender: NSMenuItem) {
    PlayerCore.active.toggleBlackBars()
  }

  @objc func toggleAuto(_ sender: NSMenuItem) {
    let newValue = !Preference.bool(for: .isaAutoRemoveBlackBars)
    Preference.set(newValue, for: .isaAutoRemoveBlackBars)
    if newValue, !PlayerCore.active.isBlackBarRemovalOn, PlayerCore.active.info.state.active {
      PlayerCore.active.setBlackBarRemoval(true)
    }
  }
}
