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
  /// Turn black bar removal on for every file as soon as it loads.
  static let isaAutoRemoveBlackBars = Preference.Key("isaAutoRemoveBlackBars")
  /// Only crop the baked-in bars and keep the whole picture (no zoom to fill the screen).
  static let isaBlackBarsKeepWholePicture = Preference.Key("isaBlackBarsKeepWholePicture")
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
  /// Smooth zoom in progress, and the `video-zoom` to return to when it ends.
  var zoomTimer: Timer?
  var restZoom: Double?
  var finalPanscan: Double?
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
    return dir.appendingPathComponent("blackbars.json")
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
    if enabled {
      applyBlackBarRemoval(showOSD: showOSD)
    } else {
      if showOSD {
        // Asked for by the user while watching: zoom back out smoothly.
        isaSetPictureGeometry(crop: "", panscan: 0, animated: true)
        sendOSD(.custom("Black bars: Off"))
      } else {
        resetBlackBarCrop()
      }
    }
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
    // Never carry a crop over from the previous file (or a watch-later resume).
    resetBlackBarCrop()
    if !state.enabled && Preference.bool(for: .isaAutoRemoveBlackBars) {
      state.enabled = true
    }
    if state.enabled {
      state.generation += 1
      applyBlackBarRemoval(showOSD: false)
    }
    mainWindow.isaUpdateBlackBarsButton()
  }

  /// Re-apply with the current settings, e.g. after "Keep whole picture" changed.
  func isaReapplyBlackBars() {
    guard info.isaBlackBars.enabled else { return }
    info.isaBlackBars.generation += 1
    applyBlackBarRemoval(showOSD: true)
  }

  /// "A" key (script-message isa-cycle-audio): next audio track, wrapping around, never "off"
  /// (mpv's own `cycle audio` includes off). The usual track OSD shows the new track.
  func isaCycleAudio() {
    let tracks = info.audioTracks.sorted { $0.id < $1.id }
    guard !tracks.isEmpty else { sendOSD(.custom("No audio tracks")); return }
    let i = tracks.firstIndex { $0.id == info.aid } ?? -1
    setTrack(tracks[(i + 1) % tracks.count].id, forType: .audio)
  }

  /// "V" key (script-message isa-cycle-sub): next subtitle track, then off, then the first again.
  /// Makes subtitles visible (an earlier V / Ctrl+V may have hidden them) and redraws the paused
  /// frame, so the new track's line appears at once instead of after pressing play.
  func isaCycleSubtitles() {
    let tracks = info.subTracks.sorted { $0.id < $1.id }
    guard !tracks.isEmpty else { sendOSD(.custom("No subtitle tracks")); return }
    let i = tracks.firstIndex { $0.id == info.sid } ?? -1
    let next = i + 1 < tracks.count ? tracks[i + 1].id : 0     // 0 = off
    if next != 0 && !mpv.getFlag(MPVOption.Subtitles.subVisibility) {
      mpv.setFlag(MPVOption.Subtitles.subVisibility, true)
    }
    setTrack(next, forType: .sub)
    isaRedrawBlendedSubtitles()
  }

  private func resetBlackBarCrop() {
    isaSetPictureGeometry(crop: "", panscan: 0, animated: false)
  }

  // MARK: Smooth zoom

  /// End a running zoom animation at once, at its final size.
  func isaFinishPictureZoom() {
    let zoomState = info.isaBlackBars
    guard let timer = zoomState.zoomTimer else { return }
    timer.invalidate()
    zoomState.zoomTimer = nil
    if let final = zoomState.finalPanscan { mpv.setDouble(MPVOption.Video.panscan, final) }
    if let rest = zoomState.restZoom { mpv.setDouble(MPVOption.Video.videoZoom, rest) }
    zoomState.restZoom = nil
    zoomState.finalPanscan = nil
  }

  /// Scale (window pixels per video pixel) mpv draws a `w`×`h` picture at in a `W`×`H` window:
  /// fitted for panscan 0, filling for panscan 1, linear in between.
  private static func isaScale(_ w: Double, _ h: Double, in W: Double, _ H: Double, panscan: Double) -> Double {
    let fit = min(W / w, H / h), fill = max(W / w, H / h)
    return fit + (fill - fit) * panscan
  }

  /// Parse mpv's "WxH+X+Y".
  private static func isaCropSize(_ spec: String) -> (w: Double, h: Double)? {
    let parts = spec.split(whereSeparator: { "x+".contains($0) }).compactMap { Double($0) }
    return parts.count >= 2 && parts[0] > 0 && parts[1] > 0 ? (parts[0], parts[1]) : nil
  }

  /// Switch the picture to a new crop and fill setting.
  ///
  /// Animated, the picture grows (or shrinks) from the size it has on screen now to its new size
  /// over about half a second, like a camera zoom, instead of jumping. How: the new crop and
  /// panscan are set at once together with a `video-zoom` that cancels the size change, so that
  /// frame looks exactly as before (the bars being cut are black, as is the window behind them);
  /// then the zoom is eased back to where it was. The size is worked out again on every step from
  /// the window's current size, so it stays right while the window itself changes shape (windowed,
  /// the window follows the new picture shape at the same time).
  func isaSetPictureGeometry(crop: String, panscan: Double, animated: Bool) {
    let zoomState = info.isaBlackBars
    zoomState.zoomTimer?.invalidate()
    zoomState.zoomTimer = nil
    // An animation that was cut short leaves its zoom behind: start from the size on screen.
    let restZoom = zoomState.restZoom ?? mpv.getDouble(MPVOption.Video.videoZoom)
    zoomState.restZoom = restZoom

    func applyNow() {
      _ = mpv.setString(MPVOption.Video.videoCrop, crop)
      mpv.setDouble(MPVOption.Video.panscan, panscan)
      mpv.setDouble(MPVOption.Video.videoZoom, restZoom)
      zoomState.restZoom = nil
      isaRedrawBlendedSubtitles()
    }

    // Full frame in display pixels (non-square pixels and rotated video: no animation).
    let fw = Double(mpv.getInt(MPVProperty.width)), fh = Double(mpv.getInt(MPVProperty.height))
    let par = mpv.getDouble("video-params/par")
    let W = Double(mpv.getInt(MPVProperty.osdWidth)), H = Double(mpv.getInt(MPVProperty.osdHeight))
    guard animated, info.state.active, mainWindow.loaded, !isInMiniPlayer,
          UserDefaults.standard.object(forKey: "isaSmoothZoom") as? Bool ?? true,
          fw > 0, fh > 0, W > 0, H > 0, abs(par - 1) < 0.01 || par == 0,
          mpv.getInt(MPVProperty.videoParamsRotate) == 0 else {
      applyNow()
      return
    }

    let oldCrop = mpv.getString(MPVOption.Video.videoCrop) ?? ""
    let oldSize = PlayerCore.isaCropSize(oldCrop) ?? (fw, fh)
    let newSize = PlayerCore.isaCropSize(crop) ?? (fw, fh)
    let oldPanscan = mpv.getDouble(MPVOption.Video.panscan)
    let currentZoom = mpv.getDouble(MPVOption.Video.videoZoom)
    let startScale = PlayerCore.isaScale(oldSize.w, oldSize.h, in: W, H, panscan: oldPanscan) * pow(2, currentZoom - restZoom)
    let endScale = PlayerCore.isaScale(newSize.w, newSize.h, in: W, H, panscan: panscan)
    guard oldCrop != crop || abs(startScale - endScale) / endScale > 0.002 else {
      applyNow()
      return
    }

    // While animating, panscan is held at 0 or 1 - whichever already draws the new picture closest
    // to its size on screen now - and `video-zoom` makes up the difference. Windowed, that choice
    // keeps the picture still while the window changes to the new shape (that resize blocks
    // this thread, so no step can run during it): going to a wider picture the width stays and
    // "fit" follows it; going back to the full frame "fill" does.
    let fitScale = PlayerCore.isaScale(newSize.w, newSize.h, in: W, H, panscan: 0)
    let fillScale = PlayerCore.isaScale(newSize.w, newSize.h, in: W, H, panscan: 1)
    let holdPanscan: Double = abs(log2(startScale / fitScale)) <= abs(log2(startScale / fillScale)) ? 0 : 1
    let holdScale = holdPanscan == 0 ? fitScale : fillScale

    // One step with the renderer held, so no frame is drawn with only some of the settings.
    mpv.lockAndSetOpenGLContext()
    _ = mpv.setString(MPVOption.Video.videoCrop, crop, level: .verbose)
    mpv.setDouble(MPVOption.Video.panscan, holdPanscan, level: .verbose)
    mpv.setDouble(MPVOption.Video.videoZoom, restZoom + log2(startScale / holdScale), level: .verbose)
    mpv.unlockOpenGLContext()

    let duration = 0.5
    var started: Double?
    let begun = CACurrentMediaTime()
    var from = startScale
    let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
      guard let self, self.info.state.active, zoomState.zoomTimer === timer else { timer.invalidate(); return }
      let W = Double(self.mpv.getInt(MPVProperty.osdWidth)), H = Double(self.mpv.getInt(MPVProperty.osdHeight))
      guard W > 0, H > 0 else { return }
      let hold = PlayerCore.isaScale(newSize.w, newSize.h, in: W, H, panscan: holdPanscan)
      let target = PlayerCore.isaScale(newSize.w, newSize.h, in: W, H, panscan: panscan)
      if started == nil, !self.mainWindow.fsState.isFullscreen,
         !UserDefaults.standard.bool(forKey: "isaTestFixedWindow"),
         abs(W / H - newSize.w / newSize.h) > 0.01 * (newSize.w / newSize.h),
         CACurrentMediaTime() - begun < 0.8 {
        // Windowed, the window is about to take the new picture's shape (the picture itself
        // stays as it is): wait for that before moving anything.
        return
      }
      if started == nil {
        // The clock starts at the first step, after any window resize, from the size on screen then.
        started = CACurrentMediaTime()
        from = hold * pow(2, self.mpv.getDouble(MPVOption.Video.videoZoom) - restZoom)
      }
      let t = min(1, (CACurrentMediaTime() - started!) / duration)
      if t >= 1 || abs(from - target) / target < 0.002 {
        timer.invalidate()
        zoomState.zoomTimer = nil
        zoomState.restZoom = nil
        self.mpv.lockAndSetOpenGLContext()
        self.mpv.setDouble(MPVOption.Video.panscan, panscan, level: .verbose)
        self.mpv.setDouble(MPVOption.Video.videoZoom, restZoom, level: .verbose)
        self.mpv.unlockOpenGLContext()
        self.isaRedrawBlendedSubtitles()
        return
      }
      // Ease out: the picture starts moving on the first step after the click and settles gently
      // (ease-in-out spent its first 100 ms almost still, which read as a delay).
      let e = 1 - pow(1 - t, 3)
      let scale = from + (target - from) * e
      self.mpv.setDouble(MPVOption.Video.videoZoom, restZoom + log2(scale / hold), level: .verbose)
      // A 24 fps film only redraws 24 times a second; redraw on every step of the screen instead,
      // so the zoom moves at the screen's own rate (60 or 120 Hz).
      self.mainWindow.videoView.videoLayer.update(force: true)
    }
    zoomState.zoomTimer = timer
    zoomState.finalPanscan = panscan
    RunLoop.main.add(timer, forMode: .common)
  }

  /// Subtitles are blended into the video frame (see MPVController). While paused, mpv reuses the
  /// frame with the subtitle it already drew for the old crop/zoom, which is now out of view.
  /// A zero-length exact seek re-decodes the current frame and draws the subtitle again for the new
  /// crop/zoom straight away (during playback every new frame does this by itself).
  private func isaRedrawBlendedSubtitles() {
    guard info.state.active, mpv.getFlag(MPVOption.PlaybackControl.pause) else { return }
    _ = mpv.command(rawString: "seek 0 relative+exact")
  }

  private func applyBlackBarRemoval(showOSD: Bool) {
    let state = info.isaBlackBars
    guard let url = info.currentURL else { return }

    // Streams can't be scanned without downloading them: just fill the screen.
    guard url.isFileURL, !info.isNetworkResource else {
      applyBlackBarResult(nil, showOSD: showOSD)
      return
    }

    let path = url.path
    if state.cache[path] == nil, let known = ISABlackBarDiskCache.get(path) { state.cache[path] = known }
    if let cached = state.cache[path] {
      applyBlackBarResult(cached, showOSD: showOSD)
      return
    }

    // Not known yet (pressed within seconds of opening): finish the check now, at full speed.
    let generation = state.generation
    state.prefetch?.cancel()
    if showOSD { sendOSD(.custom("Finding black bars…")) }
    isaDetectBlackBars(path: path, background: false) { [weak self] result in
      guard let self, state.generation == generation, state.enabled, self.info.currentURL?.path == path else { return }
      self.applyBlackBarResult(result, showOSD: showOSD)
    }
  }

  private func applyBlackBarResult(_ result: ISABlackBarResult?, showOSD: Bool) {
    let keepWholePicture = Preference.bool(for: .isaBlackBarsKeepWholePicture)
    let message: String
    let crop: String
    if let result, result.hasBars {
      crop = "\(result.width)x\(result.height)+\(result.x)+\(result.y)"
      message = keepWholePicture ? "Black bars removed" : "Black bars removed · Filling screen"
    } else {
      crop = ""
      message = keepWholePicture ? "No black bars in this video" : "Filling screen"
    }
    // `showOSD` is true when the user asked for it while watching (button, B, menu): zoom in
    // smoothly. When a file opens the picture simply starts in its final shape.
    isaSetPictureGeometry(crop: crop, panscan: keepWholePicture ? 0 : 1, animated: showOSD)
    if showOSD { sendOSD(.custom(message)) }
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
    let item = NSMenuItem(title: "Remove Black Bars", action: #selector(toggleBlackBars(_:)), keyEquivalent: "")
    item.target = shared
    return item
  }()

  static let keepWholePictureItem: NSMenuItem = {
    let item = NSMenuItem(title: "Keep Whole Picture (Don't Zoom to Fill)",
                          action: #selector(toggleKeepWholePicture(_:)), keyEquivalent: "")
    item.target = shared
    item.indentationLevel = 1
    return item
  }()

  static let autoItem: NSMenuItem = {
    let item = NSMenuItem(title: "Remove Black Bars Automatically",
                          action: #selector(toggleAuto(_:)), keyEquivalent: "")
    item.target = shared
    item.indentationLevel = 1
    return item
  }()

  /// Insert the items into the Video menu, right after the Crop submenu.
  static func install(in videoMenu: NSMenu, after cropMenu: NSMenu) {
    let cropIndex = videoMenu.items.firstIndex { $0.submenu === cropMenu } ?? (videoMenu.items.count - 1)
    var index = cropIndex + 1
    for item in [NSMenuItem.separator(), removeBlackBarsItem, keepWholePictureItem, autoItem, NSMenuItem.separator()] {
      videoMenu.insertItem(item, at: index)
      index += 1
    }
  }

  static func updateStates() {
    removeBlackBarsItem.state = PlayerCore.active.isBlackBarRemovalOn ? .on : .off
    keepWholePictureItem.state = Preference.bool(for: .isaBlackBarsKeepWholePicture) ? .on : .off
    autoItem.state = Preference.bool(for: .isaAutoRemoveBlackBars) ? .on : .off
  }

  func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    if menuItem === ISAMenuActions.removeBlackBarsItem {
      return PlayerCore.active.info.state.active
    }
    return true
  }

  @objc func toggleBlackBars(_ sender: NSMenuItem) {
    PlayerCore.active.toggleBlackBars()
  }

  @objc func toggleKeepWholePicture(_ sender: NSMenuItem) {
    Preference.set(!Preference.bool(for: .isaBlackBarsKeepWholePicture), for: .isaBlackBarsKeepWholePicture)
    PlayerCore.active.isaReapplyBlackBars()
  }

  @objc func toggleAuto(_ sender: NSMenuItem) {
    let newValue = !Preference.bool(for: .isaAutoRemoveBlackBars)
    Preference.set(newValue, for: .isaAutoRemoveBlackBars)
    if newValue, !PlayerCore.active.isBlackBarRemovalOn, PlayerCore.active.info.state.active {
      PlayerCore.active.setBlackBarRemoval(true)
    }
  }
}
