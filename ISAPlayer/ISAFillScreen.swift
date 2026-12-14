//
//  ISAFillScreen.swift
//  ISA Player
//
//  Fill screen (B key, the bar's button): the picture grows smoothly from the centre until it
//  covers the whole screen (or window) it is on, laptop or monitor, and stops exactly there.
//
//  One mechanism: mpv's `video-zoom` and `video-pan-x/y`. Nothing is cropped (a crop change
//  reaches the screen only with later film frames, which made the old black bar removal zoom
//  twice). The bars baked into a film are simply pushed off the screen by the zoom.
//
//  The motion itself is done by the video layer's transform, which the screen updates on every
//  refresh whatever the film's frame rate. mpv's zoom changes once, when the picture comes to
//  rest, on the same drawn frame as the transform goes back to none (ViewLayer.isaQueueHandover),
//  so the hand-over can't be seen: both describe the same picture.
//

import AppKit
import QuartzCore

/// Where the picture is, in terms that don't depend on the view's size: `zoom` times the
/// normal (fitted) size, and the picture's centre moved by `pan` (fractions of the zoomed
/// picture's width and height, like mpv's video-pan-x/y).
struct ISAFillGeometry: Equatable {
  var zoom = 1.0
  var panX = 0.0
  var panY = 0.0
  static let normal = ISAFillGeometry()
}

struct ISAFillState {
  /// 1 = filled, 0 = normal: where the picture is going (or rests).
  var target = 0.0
  /// What the screen shows now.
  var current = ISAFillGeometry.normal
  /// What mpv itself draws (the layer transform makes up the difference while moving).
  var mpvGeometry = ISAFillGeometry.normal
  /// The running animation.
  var timer: Timer?
  var segmentStart = ISAFillGeometry.normal
  var segmentBegan = 0.0
  var segmentDuration = 0.5
  var handoverQueuedAt: Double?
  /// Subtitle size and margin set while filled (kept on screen at their normal size and place).
  var subtitleZoom = 1.0
  var userSubMargin: Double?
  var observing = false
  /// The frame size found when the move started.
  var frame: (w: Double, h: Double)?
}

extension PlayerCore {

  // MARK: Geometry

  /// The view's size in pixels (what mpv draws into), or nil before there is a picture.
  private func isaViewPixels() -> (w: Double, h: Double)? {
    let view = mainWindow.videoView
    let px = view.convertToBacking(view.bounds).size
    guard px.width > 1, px.height > 1 else { return nil }
    return (Double(px.width), Double(px.height))
  }

  /// The whole frame in display pixels, nil when it can't be zoomed (no video, rotated, or
  /// non-square pixels: those keep the normal picture).
  private func isaFrameSize() -> (w: Double, h: Double)? {
    // While moving, the size found at the start (asking mpv can wait for its next film frame,
    // which would hold up the animation's steps).
    if info.isaBlackBars.fill.timer != nil, let f = info.isaBlackBars.fill.frame { return f }
    let fw = Double(mpv.getInt(MPVProperty.width)), fh = Double(mpv.getInt(MPVProperty.height))
    let par = mpv.getDouble("video-params/par")
    guard fw > 0, fh > 0, abs(par - 1) < 0.01 || par == 0,
          mpv.getInt(MPVProperty.videoParamsRotate) == 0 else { return nil }
    info.isaBlackBars.fill.frame = (fw, fh)
    return (fw, fh)
  }

  /// The filled picture for the view as it is now: the real picture (bars left out, when known)
  /// just covers the view on all sides, centred.
  func isaFilledGeometry() -> ISAFillGeometry {
    guard let f = isaFrameSize(), let v = isaViewPixels() else { return .normal }
    var r = (x: 0.0, y: 0.0, w: f.w, h: f.h)
    if case .some(.some(let found)) = isaKnownPictureRect(), found.hasBars,
       found.frameWidth == Int(f.w), found.frameHeight == Int(f.h), found.width > 0, found.height > 0 {
      r = (Double(found.x), Double(found.y), Double(found.width), Double(found.height))
    }
    let fit = min(v.w / f.w, v.h / f.h)
    let zoom = max(v.w / (r.w * fit), v.h / (r.h * fit))
    // mpv centres the zoomed frame; move it so the picture's centre is in the middle.
    let panX = -((r.x + r.w / 2) - f.w / 2) / f.w
    let panY = -((r.y + r.h / 2) - f.h / 2) / f.h
    return ISAFillGeometry(zoom: max(1, zoom), panX: panX, panY: panY)
  }

  private func isaGeometry(for target: Double) -> ISAFillGeometry {
    target > 0.5 ? isaFilledGeometry() : .normal
  }

  /// The layer transform that shows geometry `g` while mpv draws `info.isaBlackBars.fill.mpvGeometry`.
  private func isaFillTransform(_ g: ISAFillGeometry) -> CATransform3D {
    let fill = info.isaBlackBars.fill
    let view = mainWindow.videoView, layer = view.videoLayer
    guard let v = isaViewPixels(), let f = isaFrameSize() else { return CATransform3DIdentity }
    let base = fill.mpvGeometry
    let fit = min(v.w / f.w, v.h / f.h)
    // Screen pixels, top-left origin. A frame point at offset d from the frame's centre is drawn
    // at  centre + zoom·fit·d + pan·(zoom·fit·frame size).
    let s = g.zoom / base.zoom
    let ox = fit * f.w * (g.zoom * g.panX - s * base.zoom * base.panX)
    let oy = fit * f.h * (g.zoom * g.panY - s * base.zoom * base.panY)
    let dx = v.w / 2 * (1 - s) + ox, dy = v.h / 2 * (1 - s) + oy
    let toPoints = Double(view.bounds.width) / v.w
    let bw = Double(layer.bounds.width), bh = Double(layer.bounds.height)
    let oxp = dx * toPoints, oyDown = dy * toPoints
    let oyp = layer.isGeometryFlipped ? oyDown : bh * (1 - s) - oyDown
    let ax = Double(layer.anchorPoint.x) * bw, ay = Double(layer.anchorPoint.y) * bh
    var t = CATransform3DMakeTranslation(CGFloat(oxp + (s - 1) * ax), CGFloat(oyp + (s - 1) * ay), 0)
    t = CATransform3DScale(t, CGFloat(s), CGFloat(s), 1)
    return t
  }

  /// mpv draws geometry `g` (and subtitles stay inside the screen at their normal size).
  private func isaSetMPVGeometry(_ g: ISAFillGeometry) {
    let fill = info.isaBlackBars
    mpv.setDouble(MPVOption.Video.videoZoom, log2(g.zoom), level: .verbose)
    mpv.setDouble(MPVOption.Video.videoPanX, g.panX, level: .verbose)
    mpv.setDouble(MPVOption.Video.videoPanY, g.panY, level: .verbose)
    fill.fill.mpvGeometry = g
    isaPlaceSubtitles(for: g)
  }

  // MARK: Subtitles

  /// Subtitles are drawn into the video frame, so the zoom would make them bigger and push them
  /// off the bottom of the screen with the bars. While filled they are drawn smaller by the zoom
  /// and raised to the bottom of what is on screen, so they look exactly as they do normally.
  private func isaPlaceSubtitles(for g: ISAFillGeometry) {
    let state = info.isaBlackBars
    let wanted = g.zoom
    let oldZoom = state.fill.subtitleZoom
    // The user's own size and margin (what they set, without our correction).
    let userScale = mpv.getDouble(MPVOption.Subtitles.subScale) * oldZoom
    if state.fill.userSubMargin == nil { state.fill.userSubMargin = mpv.getDouble(MPVOption.Subtitles.subMarginY) }
    let userMargin = state.fill.userSubMargin ?? 22
    if abs(wanted - 1) < 1e-6 {
      if abs(oldZoom - 1) > 1e-6 { mpv.setDouble(MPVOption.Subtitles.subScale, userScale, level: .verbose) }
      mpv.setDouble(MPVOption.Subtitles.subMarginY, userMargin, level: .verbose)
      state.fill.subtitleZoom = 1
      state.fill.userSubMargin = nil
      return
    }
    guard let v = isaViewPixels(), let f = isaFrameSize() else { return }
    let fit = min(v.w / f.w, v.h / f.h)
    // Lowest frame row on screen, then the same gap below the subtitle as normally (in the
    // 720-line units mpv measures subtitle margins in).
    let centreY = f.h / 2 - g.panY * f.h
    let visibleBottom = min(f.h, centreY + v.h / (2 * fit * g.zoom))
    let margin = 720 * (f.h - visibleBottom) / f.h + userMargin / g.zoom
    mpv.setDouble(MPVOption.Subtitles.subScale, userScale / wanted, level: .verbose)
    mpv.setDouble(MPVOption.Subtitles.subMarginY, max(0, min(600, margin)), level: .verbose)
    state.fill.subtitleZoom = wanted
  }

  /// The subtitle size the user chose (mpv's value without the fill correction).
  var isaUserSubScale: Double { mpv.getDouble(MPVOption.Subtitles.subScale) * info.isaBlackBars.fill.subtitleZoom }

  // MARK: Moving

  /// Fill (true) or back to normal (false). Animated: grows or shrinks smoothly from wherever the
  /// picture is now, also reversing a move still running.
  func isaFill(_ on: Bool, animated: Bool) {
    isaFillObserveView()
    let state = info.isaBlackBars
    state.fill.target = on ? 1 : 0
    guard animated, info.state.active, mainWindow.loaded, !isInMiniPlayer,
          isaFrameSize() != nil, isaViewPixels() != nil,
          UserDefaults.standard.object(forKey: "isaSmoothZoom") as? Bool ?? true else {
      isaFillSettle()
      return
    }
    isaFillStartSegment()
  }

  /// The right fill size changed (the picture's real area was measured): glide there.
  func isaFillRetarget() {
    let state = info.isaBlackBars
    guard state.fill.target > 0.5 else { return }
    let goal = isaFilledGeometry()
    if state.fill.timer == nil && goal == state.fill.current { return }
    PlayerCore.isaZoomLog("retarget zoom \(goal.zoom)")
    if info.state.active, mainWindow.loaded, !isInMiniPlayer { isaFillStartSegment() } else { isaFillSettle() }
  }

  /// Back to the normal picture at once, no transform (a new file, the player closing).
  func isaFillReset() {
    let state = info.isaBlackBars
    state.fill.timer?.invalidate()
    state.fill.timer = nil
    state.fill.handoverQueuedAt = nil
    mainWindow.videoView.videoLayer.isaResetZoomTransform()
    state.fill.target = 0
    state.fill.current = .normal
    isaSetMPVGeometry(.normal)
  }

  /// End a running move at once, at its end (before the position is saved, and for tests).
  func isaFinishPictureZoom() {
    guard info.isaBlackBars.fill.timer != nil else { return }
    isaFillSettle()
  }

  /// Straight to the resting picture for the current target and view size.
  private func isaFillSettle() {
    let state = info.isaBlackBars
    state.fill.timer?.invalidate()
    state.fill.timer = nil
    state.fill.handoverQueuedAt = nil
    let goal = isaGeometry(for: state.fill.target)
    mainWindow.videoView.videoLayer.isaResetZoomTransform()
    state.fill.current = goal
    isaSetMPVGeometry(goal)
    mainWindow.videoView.videoLayer.update(force: true)
    isaRedrawBlendedSubtitles()
  }

  private func isaFillStartSegment() {
    let state = info.isaBlackBars
    if state.fill.timer == nil { state.fill.frame = nil; _ = isaFrameSize() }
    let layer = mainWindow.videoView.videoLayer
    // mpv must draw the normal picture while the layer moves it: if it rests filled, hand over
    // first (mpv back to normal and the transform showing the same filled picture, one frame).
    if state.fill.mpvGeometry != .normal {
      let now = state.fill.current
      layer.isaHoldDrawing(true)
      isaSetMPVGeometry(.normal)
      layer.isaHoldDrawing(false)
      layer.isaQueueHandover(isaFillTransform(now))
      state.fill.handoverQueuedAt = CACurrentMediaTime()
      PlayerCore.isaZoomLog("handover to layer at zoom \(now.zoom)")
    }
    let goal = isaGeometry(for: state.fill.target)
    state.fill.segmentStart = state.fill.current
    state.fill.segmentBegan = 0
    // A full move takes half a second; part of one (reversing half-way) takes its part.
    let span = abs(log2(goal.zoom) - log2(state.fill.current.zoom))
    let full = max(abs(log2(isaFilledGeometry().zoom)), 0.01)
    state.fill.segmentDuration = max(0.2, 0.5 * min(1, span / full))
    if state.fill.timer != nil { return }
    let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] timer in
      guard let self, self.info.isaBlackBars.fill.timer === timer else { timer.invalidate(); return }
      self.isaFillStep()
    }
    state.fill.timer = timer
    PlayerCore.isaZoomLog("move start target \(state.fill.target)")
    RunLoop.main.add(timer, forMode: .common)
  }

  private func isaFillStep() {
    let state = info.isaBlackBars
    let layer = mainWindow.videoView.videoLayer
    guard info.state.active else { isaFillSettle(); return }
    let now = CACurrentMediaTime()
    // Wait for the hand-over frame to be on screen (at most half a second).
    if let queued = state.fill.handoverQueuedAt {
      if layer.isaHandoverPending {
        guard now - queued > 0.6 else { return }
        // Not drawn in time (no frame came): show the transform now and go on. mpv already has
        // the matching settings, so at worst one frame shows them a moment apart.
        PlayerCore.isaZoomLog("handover late: forced")
        layer.isaForceHandover()
      }
      state.fill.handoverQueuedAt = nil
      if state.fill.mpvGeometry != .normal {
        // The resting hand-over at the end of a move was drawn: done.
        state.fill.timer?.invalidate()
        state.fill.timer = nil
        PlayerCore.isaZoomLog("move done zoom \(state.fill.mpvGeometry.zoom)")
        isaRedrawBlendedSubtitles()
        return
      }
    }
    if state.fill.segmentBegan == 0 { state.fill.segmentBegan = now }
    // The end is worked out again on every step, so it stays right while the view changes size.
    let goal = isaGeometry(for: state.fill.target)
    let t = min(1, (now - state.fill.segmentBegan) / state.fill.segmentDuration)
    let e = 0.5 - 0.5 * cos(Double.pi * t)
    let a = state.fill.segmentStart
    // Zoom moves evenly in log space (a camera zoom), the centre in a straight line.
    let g = ISAFillGeometry(zoom: exp(Foundation.log(a.zoom) + (Foundation.log(goal.zoom) - Foundation.log(a.zoom)) * e),
                            panX: a.panX + (goal.panX - a.panX) * e,
                            panY: a.panY + (goal.panY - a.panY) * e)
    state.fill.current = g
    if t < 1 {
      CATransaction.begin(); CATransaction.setDisableActions(true)
      layer.transform = isaFillTransform(g)
      CATransaction.commit()
      return
    }
    if goal == .normal {
      CATransaction.begin(); CATransaction.setDisableActions(true)
      layer.transform = CATransform3DIdentity
      CATransaction.commit()
      state.fill.timer?.invalidate()
      state.fill.timer = nil
      PlayerCore.isaZoomLog("move done normal")
      return
    }
    // At rest filled: mpv draws it and the transform goes back to none on the same frame.
    layer.isaHoldDrawing(true)
    isaSetMPVGeometry(goal)
    layer.isaHoldDrawing(false)
    layer.isaQueueHandover(CATransform3DIdentity)
    state.fill.handoverQueuedAt = now
  }

  // MARK: View changes

  /// Full screen on or off, another display, a window resize: the filled picture is recomputed
  /// for the new view at once (no animation; the view itself is what changes).
  private func isaFillObserveView() {
    let state = info.isaBlackBars
    guard !state.fill.observing else { return }
    state.fill.observing = true
    let view = mainWindow.videoView
    view.postsFrameChangedNotifications = true
    let names: [(NSNotification.Name, Any?)] = [
      (NSView.frameDidChangeNotification, view),
      (NSWindow.didChangeScreenNotification, nil),
      (NSWindow.didChangeBackingPropertiesNotification, nil),
      (NSApplication.didChangeScreenParametersNotification, nil),
    ]
    for (name, object) in names {
      NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] note in
        guard let self else { return }
        if let win = note.object as? NSWindow, win !== self.mainWindow.window { return }
        self.isaFillViewChanged()
      }
    }
  }

  private func isaFillViewChanged() {
    let state = info.isaBlackBars
    guard state.fill.target > 0.5, state.fill.timer == nil, info.state.active else { return }
    let goal = isaFilledGeometry()
    guard goal != state.fill.mpvGeometry else { return }
    state.fill.current = goal
    isaSetMPVGeometry(goal)
  }
}
