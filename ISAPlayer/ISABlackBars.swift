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
  /// mpv's window-scale observer is paused for the zoom (see MPVController.isaHoldWindowScale).
  var windowScaleHeld = false
  /// Ends a running full-screen (layer) zoom at once, at its final size.
  var finishLayerZoom: (() -> Void)?
  /// Bumped on every crop change, so only the latest one is checked (see isaSetVideoCrop).
  var cropCheck = 0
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

  private func resetBlackBarCrop() {
    isaSetPictureGeometry(crop: "", panscan: 0, animated: false)
  }

  // MARK: Smooth zoom

  /// End a running zoom animation at once, at its final size.
  func isaFinishPictureZoom() {
    let zoomState = info.isaBlackBars
    if let finish = zoomState.finishLayerZoom { finish(); return }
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
    // A full-screen zoom still running: finish it first (mpv then holds its end state).
    zoomState.finishLayerZoom?()
    zoomState.zoomTimer?.invalidate()
    zoomState.zoomTimer = nil
    func holdWindowScale(_ hold: Bool) {
      guard zoomState.windowScaleHeld != hold else { return }
      zoomState.windowScaleHeld = hold
      mpv.isaHoldWindowScale(hold)
    }
    // Before any other call into mpv: with window-scale watched, each read below can wait for the
    // next film frame.
    if animated { holdWindowScale(true) }
    // The picture's resting zoom is always none: black bar removal is the only thing that zooms,
    // and only while it animates. A zoom left over from anything else (an animation cut short, an
    // old resume file) is ignored, so every switch lands on the right picture. (Taking the zoom
    // found on screen as the resting one made a stray zoom permanent: over-zoomed picture, and B
    // could no longer bring the bars back.)
    let restZoom = 0.0
    zoomState.restZoom = restZoom

    func applyNow() {
      isaSetVideoCrop(crop)
      mpv.setDouble(MPVOption.Video.panscan, panscan)
      mpv.setDouble(MPVOption.Video.videoZoom, restZoom)
      zoomState.restZoom = nil
      holdWindowScale(false)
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

    // Full screen (the window keeps its shape): move the picture with the video layer's transform,
    // which the screen updates on every refresh, whatever the film's frame rate.
    // Needs: playing (a crop change reaches the screen with the next film frames), one side being
    // the whole frame fitted, and the crop only cutting rows (or columns) that fitting leaves
    // outside the picture anyway, so changing the crop alone changes nothing on screen.
    func cropIsInvisible(_ spec: String) -> Bool {
      let r = PlayerCore.isaCropRect(spec, frame: (fw, fh))
      let s0 = PlayerCore.isaScale(fw, fh, in: W, H, panscan: 0), s1 = PlayerCore.isaScale(r.w, r.h, in: W, H, panscan: 0)
      return abs(s1 - s0) / s0 < 0.001 &&
        abs(s1 * (fw / 2 - r.x - r.w / 2)) < 1.5 && abs(s1 * (fh / 2 - r.y - r.h / 2)) < 1.5
    }
    if mainWindow.fsState.isFullscreen || UserDefaults.standard.bool(forKey: "isaTestFixedWindow"),
       !UserDefaults.standard.bool(forKey: "isaZoomWithMpv"), info.state == .playing,
       (oldCrop.isEmpty && oldPanscan == 0) || (crop.isEmpty && panscan == 0),
       cropIsInvisible(oldCrop), cropIsInvisible(crop), abs(restZoom) < 1e-6, abs(currentZoom) < 1e-6,
       mpv.getDouble(MPVOption.Video.videoPanX) == 0, mpv.getDouble(MPVOption.Video.videoPanY) == 0 {
      zoomState.restZoom = nil
      isaLayerZoom(from: (oldCrop, oldPanscan), to: (crop, panscan), frame: (fw, fh), hold: holdWindowScale)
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
    // When the new crop alone changes nothing on screen (fitted picture, crop only cutting the
    // bars), set it first and the zoom only once it is on the picture: a crop that arrives late
    // (a buffering stream) would otherwise land in the middle or after the zoom and move the
    // picture a second time.
    let cropFirst = oldCrop != crop && oldPanscan == 0 && abs(currentZoom) < 1e-6 &&
      cropIsInvisible(oldCrop) && cropIsInvisible(crop)
    func setHold() {
      mpv.setDouble(MPVOption.Video.panscan, holdPanscan, level: .verbose)
      mpv.setDouble(MPVOption.Video.videoZoom, restZoom + log2(startScale / holdScale), level: .verbose)
    }
    mpv.lockAndSetOpenGLContext()
    isaSetVideoCrop(crop, level: .verbose)
    if !cropFirst { setHold() }
    mpv.unlockOpenGLContext()

    let duration = 0.5
    var started: Double?
    let begun = CACurrentMediaTime()
    var from = startScale
    // The zoom last asked for. Each step only sends a new value (without waiting for mpv's core)
    // and reads nothing back: the screen size comes from the view, scaled to mpv's pixels.
    var lastZoom = restZoom + log2(startScale / holdScale)
    let view = mainWindow.videoView
    let viewStart = view.convertToBacking(view.bounds).size
    // Paused, a new crop reaches the picture through a short video reconfig; a redraw forced
    // before it is done can draw a black frame. So paused, the zoom starts once the crop is there.
    let wantCropH = crop.isEmpty ? mpv.getInt("video-params/crop-h") : Int(newSize.h)
    var cropShown = oldCrop == crop
    var shownAt: Double? = cropShown ? begun : nil
    let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] timer in
      guard let self, zoomState.zoomTimer === timer else {
        timer.invalidate()
        if zoomState.zoomTimer == nil { holdWindowScale(false) }
        return
      }
      // Stopped (file closing) or not done within 1.5 s (window busy, slow stream): land on the
      // final picture at once rather than leave a half-way zoom behind.
      let limit = cropShown ? (shownAt ?? begun) + 1.5 : begun + Self.isaCropWaitLimit
      if !self.info.state.active || CACurrentMediaTime() > limit {
        timer.invalidate()
        zoomState.zoomTimer = nil
        zoomState.restZoom = nil
        zoomState.finalPanscan = nil
        self.mpv.setDouble(MPVOption.Video.panscan, panscan, level: .verbose)
        self.mpv.setDouble(MPVOption.Video.videoZoom, restZoom, level: .verbose)
        holdWindowScale(false)
        return
      }
      let now = view.convertToBacking(view.bounds).size
      guard viewStart.width > 0, viewStart.height > 0, now.width > 0, now.height > 0 else { return }
      let W = W * now.width / viewStart.width, H = H * now.height / viewStart.height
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
      if started == nil, !cropShown {
        if mpv.getInt("video-out-params/crop-h") == wantCropH ||
            (!cropFirst && CACurrentMediaTime() - begun > 0.6) {
          cropShown = true
          shownAt = CACurrentMediaTime()
          PlayerCore.isaZoomLog("mpv zoom: crop on picture after \(String(format: "%.2f", shownAt! - begun)) s")
          if cropFirst {
            self.mpv.lockAndSetOpenGLContext(); setHold(); self.mpv.unlockOpenGLContext()
            lastZoom = restZoom + log2(startScale / holdScale)
            return
          }
        } else if self.info.state == .paused || cropFirst {
          return
        }
      }
      if started == nil {
        // The clock starts at the first step, after any window resize, from the size on screen then.
        started = CACurrentMediaTime()
        from = hold * pow(2, lastZoom - restZoom)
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
        holdWindowScale(false)
        self.isaRedrawBlendedSubtitles()
        return
      }
      // Sine ease in and out: moves from the first step, but by a few pixels, never a jump. (A fast
      // ease-out made the first one or two frames leap ~30% of the way, which read as a flicker;
      // the cubic ease-in-out before it sat almost still for ~100 ms.)
      let e = 0.5 - 0.5 * cos(Double.pi * t)
      let scale = from + (target - from) * e
      lastZoom = restZoom + log2(scale / hold)
      self.mpv.isaSetDoubleAsync(MPVOption.Video.videoZoom, lastZoom)
      // Paused, nothing else redraws: redraw on every step. (Playing, mpv redraws with each film
      // frame; extra redraws between them could show a black frame.)
      if self.info.state == .paused { self.mainWindow.videoView.videoLayer.update(force: true) }
    }
    zoomState.zoomTimer = timer
    zoomState.finalPanscan = panscan
    RunLoop.main.add(timer, forMode: .common)
  }

  /// Set mpv's `video-crop`, and make sure it really reaches the picture.
  ///
  /// mpv (master, Dec 2026) sometimes drops a `video-crop` change made while a film plays: the
  /// option holds the new value but the picture keeps its old crop, even 5 s later, until some other
  /// picture setting changes. Measured on a test film: 5 of 16 changes lost. That is how pressing B
  /// could leave the bars on screen. So the result is checked shortly after; if it isn't there,
  /// `video-aspect-override` is set to the picture's own shape and back (nothing changes on screen),
  /// which makes mpv apply all picture settings again - the crop included - at once.
  /// How long the zoom holds its end size waiting for a new crop to reach the screen (a buffering
  /// stream shows no new frames, so the crop can't arrive before playback goes on).
  static let isaCropWaitLimit = 10.0

  func isaSetVideoCrop(_ crop: String, level: Logger.Level = .debug) {
    _ = mpv.setString(MPVOption.Video.videoCrop, crop, level: level)
    let state = info.isaBlackBars
    state.cropCheck += 1
    let check = state.cropCheck
    let startFrame = mpv.getInt("estimated-frame-number")
    isaScheduleCropCheck(crop, check: check, startFrame: startFrame, after: 0.3, until: CACurrentMediaTime() + Self.isaCropWaitLimit)
  }

  /// mpv sometimes drops a crop change made during playback; it only counts as dropped when the
  /// film has moved on by several frames without it (a buffering stream simply hasn't drawn yet,
  /// and nudging it then would make the picture change again later).
  private func isaScheduleCropCheck(_ crop: String, check: Int, startFrame: Int, after delay: Double, until deadline: Double) {
    let state = info.isaBlackBars
    DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
      guard let self, state.cropCheck == check, self.info.state.active else { return }
      let paused = self.mpv.getFlag(MPVOption.PlaybackControl.pause)
      let moved = self.mpv.getInt("estimated-frame-number") - startFrame
      if paused || moved >= 6 {
        if self.isaMakeCropApply(crop), CACurrentMediaTime() < deadline {
          self.isaScheduleCropCheck(crop, check: check, startFrame: self.mpv.getInt("estimated-frame-number"),
                                    after: 0.5, until: deadline)
        }
      } else if CACurrentMediaTime() < deadline {
        self.isaScheduleCropCheck(crop, check: check, startFrame: startFrame, after: 0.25, until: deadline)
      }
    }
  }

  /// Re-applies the crop if mpv hasn't; true when it had to (check again later).
  @discardableResult
  private func isaMakeCropApply(_ crop: String) -> Bool {
    let want: (w: Int, h: Int)
    if let size = PlayerCore.isaCropSize(crop) {
      want = (Int(size.w), Int(size.h))
    } else {
      want = (mpv.getInt("video-params/crop-w"), mpv.getInt("video-params/crop-h"))
    }
    let got = (w: mpv.getInt("video-out-params/crop-w"), h: mpv.getInt("video-out-params/crop-h"))
    guard want.w > 0, want.h > 0, got.w > 0, got != want else { return false }
    PlayerCore.isaZoomLog("crop \"\(crop)\" not applied (\(got.w)x\(got.h)): re-applying")
    Logger.log("Black bars: crop \(crop) not applied by mpv, re-applying", level: .warning, subsystem: subsystem)
    let override = mpv.getDouble(MPVOption.Video.videoAspectOverride)
    let dw = Double(mpv.getInt("video-params/dw")), dh = Double(mpv.getInt("video-params/dh"))
    if override <= 0, dw > 0, dh > 0 {
      mpv.setDouble(MPVOption.Video.videoAspectOverride, dw / dh, level: .verbose)
      mpv.setDouble(MPVOption.Video.videoAspectOverride, override, level: .verbose)
    } else {
      _ = mpv.command(rawString: "seek 0 relative+exact")
    }
    return true
  }

  /// Test log (defaults isaZoomLog = path): one timed line per zoom step that matters.
  static func isaZoomLog(_ line: String) {
    guard let path = UserDefaults.standard.string(forKey: "isaZoomLog") else { return }
    let text = String(format: "%.3f ", CACurrentMediaTime()) + line + "\n"
    if let h = FileHandle(forWritingAtPath: path) { h.seekToEndOfFile(); h.write(text.data(using: .utf8)!); h.closeFile() }
    else { try? text.write(toFile: path, atomically: false, encoding: .utf8) }
  }

  /// Parse mpv's "WxH+X+Y" into a rect in video pixels.
  private static func isaCropRect(_ spec: String, frame: (w: Double, h: Double)) -> (x: Double, y: Double, w: Double, h: Double) {
    let p = spec.split(whereSeparator: { "x+".contains($0) }).compactMap { Double($0) }
    guard p.count >= 2, p[0] > 0, p[1] > 0 else { return (0, 0, frame.w, frame.h) }
    return (p.count >= 4 ? p[2] : (frame.w - p[0]) / 2, p.count >= 4 ? p[3] : (frame.h - p[1]) / 2, p[0], p[1])
  }

  /// The zoom done by the video layer (full screen).
  ///
  /// Of the two pictures (before and after), one shows the whole frame and contains everything the
  /// other shows: call it the wide one. mpv draws the wide one for the whole animation and the layer
  /// is scaled and moved so the screen shows the picture growing (or shrinking) smoothly. mpv's
  /// settings change only once: at the end when the wide picture is the old one (bars off → on),
  /// at the start when it is the new one (on → off). That change and the matching transform land on
  /// the same frame (ViewLayer.isaQueueHandover), so no frame is double-zoomed or snaps back.
  private func isaLayerZoom(from old: (crop: String, panscan: Double), to new: (crop: String, panscan: Double),
                            frame: (w: Double, h: Double), hold holdWindowScale: @escaping (Bool) -> Void) {
    let zoomState = info.isaBlackBars
    let layer = mainWindow.videoView.videoLayer
    let view = mainWindow.videoView
    // The wide picture: the whole frame fitted (its crop, if any, cuts nothing visible).
    let wideIsOld = old.crop.isEmpty && old.panscan == 0
    let wide = wideIsOld ? old : new, other = wideIsOld ? new : old
    let cropRect = PlayerCore.isaCropRect(other.crop, frame: frame)

    /// The layer transform that turns the wide picture into the other one `p` of the way (0...1).
    func transform(_ p: Double) -> CATransform3D {
      let pts = view.bounds.size
      let px = view.convertToBacking(view.bounds).size
      guard pts.width > 0, pts.height > 0, px.width > 0 else { return CATransform3DIdentity }
      let W = Double(px.width), H = Double(px.height), toPoints = Double(pts.width) / W
      let sW = PlayerCore.isaScale(frame.w, frame.h, in: W, H, panscan: wide.panscan)
      let sO = PlayerCore.isaScale(cropRect.w, cropRect.h, in: W, H, panscan: other.panscan)
      let k = sO / sW
      // Screen pixels, top-left origin: x' = k·x + dx (mpv centres the cropped part).
      let dx = W / 2 * (1 - k) + sO * (frame.w / 2 - cropRect.x - cropRect.w / 2)
      let dy = H / 2 * (1 - k) + sO * (frame.h / 2 - cropRect.y - cropRect.h / 2)
      let s = 1 + (k - 1) * p, ox = dx * p * toPoints, oyDown = dy * p * toPoints
      // To the layer's own coordinates (y up unless flipped), about its anchor point.
      let bw = Double(layer.bounds.width), bh = Double(layer.bounds.height)
      let flipped = layer.isGeometryFlipped
      let oy = flipped ? oyDown : bh * (1 - s) - oyDown
      let ax = Double(layer.anchorPoint.x) * bw, ay = Double(layer.anchorPoint.y) * bh
      var t = CATransform3DMakeTranslation(CGFloat(ox + (s - 1) * ax), CGFloat(oy + (s - 1) * ay), 0)
      t = CATransform3DScale(t, CGFloat(s), CGFloat(s), 1)
      return t
    }

    /// Fill setting and zoom: mpv applies these on the very next frame drawn (see isaQueueHandover).
    func setFill(_ panscan: Double) {
      // Drawing is held while they change, so no frame is drawn with only one of them.
      layer.isaHoldDrawing(true)
      mpv.setDouble(MPVOption.Video.panscan, panscan, level: .verbose)
      mpv.setDouble(MPVOption.Video.videoZoom, 0, level: .verbose)
      layer.isaHoldDrawing(false)
    }
    /// The crop reaches the screen only with later film frames (~0.15 s), but with the fill at 0 it
    /// changes nothing visible (checked by the caller), so it can change any time the fill is 0.
    func setCrop(_ crop: String) { isaSetVideoCrop(crop, level: .verbose) }
    // Bars off → on: is the new crop on screen yet? In mpv's output once video-out-params says so;
    // the one or two frames already queued for the screen pass within 0.1 s more.
    let cropH = Int(cropRect.h)
    var waitForCrop = wideIsOld && !other.crop.isEmpty
    var cropSeenAt: Double?, lastCropCheck = 0.0
    func cropOnScreen() -> Bool {
      guard waitForCrop else { return true }
      let now = CACurrentMediaTime()
      if cropSeenAt == nil, now - lastCropCheck > 0.05 {
        lastCropCheck = now
        let h = mpv.getInt("video-out-params/crop-h")
        PlayerCore.isaZoomLog("crop check \(h) want \(cropH)")
        if h == cropH { cropSeenAt = now }
      }
      guard let seen = cropSeenAt, now - seen > 0.1 else { return false }
      waitForCrop = false
      return true
    }
    var removeCropWhenShown = false

    if wideIsOld {
      // Bars off → on: the crop now (nothing changes on screen), the fill at the end.
      setCrop(other.crop)
    } else {
      // On → off: the fill goes to 0 now, on the same frame as a transform that keeps the picture
      // exactly where it is; the crop is removed once that frame is on screen.
      setFill(0)
      layer.isaQueueHandover(transform(1))
      removeCropWhenShown = !other.crop.isEmpty
    }

    let duration = 0.5
    var started: Double?
    var finished = false
    func finish() {
      guard !finished else { return }
      finished = true
      PlayerCore.isaZoomLog("finish wideIsOld=\(wideIsOld) waitForCrop=\(waitForCrop) crop-h=\(self.mpv.getInt("video-out-params/crop-h"))")
      zoomState.zoomTimer?.invalidate()
      zoomState.zoomTimer = nil
      zoomState.finishLayerZoom = nil
      if wideIsOld {
        // Bars off → on: the fill changes on the same frame as the transform goes back to none.
        if waitForCrop { setCrop(other.crop) }   // finished early: make sure (normally already done)
        setFill(other.panscan)
        layer.isaQueueHandover(CATransform3DIdentity)
      } else {
        if removeCropWhenShown { setCrop("") }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        layer.transform = CATransform3DIdentity
        CATransaction.commit()
      }
      holdWindowScale(false)
      isaRedrawBlendedSubtitles()
    }
    let layerBegun = CACurrentMediaTime()
    let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] timer in
      guard let self, zoomState.zoomTimer === timer else {
        timer.invalidate()
        if zoomState.zoomTimer == nil { layer.isaResetZoomTransform() }
        return
      }
      // Stopped, or not done within 1.5 s (a hand-over frame that never came, a crop that never
      // showed): land on the final settings with no transform, never a picture stuck half-way.
      let waitingForCrop = waitForCrop && started != nil && CACurrentMediaTime() - started! >= duration
      if !self.info.state.active ||
          CACurrentMediaTime() - layerBegun > (waitingForCrop ? Self.isaCropWaitLimit + 0.5 : 1.5) {
        finish()
        layer.isaResetZoomTransform()
        return
      }
      // Wait until a hand-over (the start of on → off) is on screen.
      guard !layer.isaHandoverPending else { return }
      if removeCropWhenShown { removeCropWhenShown = false; setCrop("") }
      if started == nil { started = CACurrentMediaTime(); PlayerCore.isaZoomLog("layer zoom start") }
      let t = min(1, (CACurrentMediaTime() - started!) / duration)
      let cropReady = t > 0.3 ? cropOnScreen() : !waitForCrop
      if t >= 1 {
        // Held at the end size until the crop is on screen (normally ~0.15 s after it was set).
        // Never give up early: the fill applied before the crop shows draws the uncropped frame
        // filled, which on a 16:9 screen is the letterboxed picture again, and then the crop's
        // arrival zooms it a second time (seen on ISA Mount films while the stream buffered).
        if cropReady || CACurrentMediaTime() - started! > Self.isaCropWaitLimit { finish() }
        return
      }
      // Sine ease in and out: moves from the first refresh, by a little, never a jump.
      let e = 0.5 - 0.5 * cos(Double.pi * t)
      CATransaction.begin(); CATransaction.setDisableActions(true)
      layer.transform = transform(wideIsOld ? e : 1 - e)
      CATransaction.commit()
    }
    zoomState.zoomTimer = timer
    zoomState.finishLayerZoom = finish
    zoomState.finalPanscan = nil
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
