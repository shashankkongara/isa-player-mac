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
  /// The user's own zoom (times the normal picture), from the zoom keys, the wheel over the Fill
  /// screen button or the Settings slider. nil: Fill screen (target 1) or the normal picture.
  var customZoom: Double?
  /// The move follows a target that keeps changing (wheel, keys, slider) instead of one eased move.
  var follow = false
  var lastStep = 0.0
  /// Subtitles are corrected so they keep their normal size and place on screen: sub-scale is the
  /// user's size divided by `subtitleZoom`, and sub-pos replaces the user's `userSubPos`.
  var subtitleZoom = 1.0
  var userSubScale: Double?
  var userSubPos: Double?
  /// The playback bar's top in points above the bottom of the video view, and how far (0…1) the
  /// subtitles have moved to stay clear of it. 0 when the bar is hidden.
  var barTop = 0.0
  var lift = 0.0
  var liftGoal = 0.0
  var liftTimer: Timer?
  /// Until then, sub-scale / sub-pos changes are our own (no on-screen message for them).
  var subEchoUntil = 0.0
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

  /// The user's zoom `m` (times the normal picture), centred like Fill screen: the centre moves
  /// to the real picture's centre as the zoom approaches the fill size.
  func isaZoomGeometry(_ m: Double) -> ISAFillGeometry {
    guard m > 1.0001 else { return .normal }
    let fill = isaFilledGeometry()
    let share = fill.zoom > 1.0001 ? min(1, Foundation.log(m) / Foundation.log(fill.zoom)) : 1
    return ISAFillGeometry(zoom: m, panX: fill.panX * share, panY: fill.panY * share)
  }

  /// Where the picture is going: the user's zoom, Fill screen or the normal picture.
  private func isaGoalGeometry() -> ISAFillGeometry {
    let fill = info.isaBlackBars.fill
    if let m = fill.customZoom { return isaZoomGeometry(m) }
    return fill.target > 0.5 ? isaFilledGeometry() : .normal
  }

  /// The picture is (or is going) anywhere but normal.
  private var isaZoomActive: Bool {
    let fill = info.isaBlackBars.fill
    return fill.target > 0.5 || fill.customZoom != nil
  }

  /// How the layer maps what mpv draws (geometry `base`) to what is shown (geometry `g`), in
  /// view pixels with a top-left origin: a drawn point y is seen at s·y + d.
  private func isaLayerMapping(_ g: ISAFillGeometry, base: ISAFillGeometry) -> (s: Double, dx: Double, dy: Double)? {
    guard let v = isaViewPixels(), let f = isaFrameSize() else { return nil }
    let fit = min(v.w / f.w, v.h / f.h)
    // A frame point at offset d from the frame's centre is drawn at
    // centre + zoom·fit·d + pan·(zoom·fit·frame size).
    let s = g.zoom / base.zoom
    let ox = fit * f.w * (g.zoom * g.panX - s * base.zoom * base.panX)
    let oy = fit * f.h * (g.zoom * g.panY - s * base.zoom * base.panY)
    return (s, v.w / 2 * (1 - s) + ox, v.h / 2 * (1 - s) + oy)
  }

  /// The layer transform that shows geometry `g` while mpv draws `base` (by default what mpv
  /// draws now).
  private func isaFillTransform(_ g: ISAFillGeometry, base: ISAFillGeometry? = nil) -> CATransform3D {
    let view = mainWindow.videoView, layer = view.videoLayer
    guard let v = isaViewPixels(),
          let (s, dx, dy) = isaLayerMapping(g, base: base ?? info.isaBlackBars.fill.mpvGeometry) else {
      return CATransform3DIdentity
    }
    let toPoints = Double(view.bounds.width) / v.w
    let bw = Double(layer.bounds.width), bh = Double(layer.bounds.height)
    let oxp = dx * toPoints, oyDown = dy * toPoints
    let oyp = layer.isGeometryFlipped ? oyDown : bh * (1 - s) - oyDown
    let ax = Double(layer.anchorPoint.x) * bw, ay = Double(layer.anchorPoint.y) * bh
    var t = CATransform3DMakeTranslation(CGFloat(oxp + (s - 1) * ax), CGFloat(oyp + (s - 1) * ay), 0)
    t = CATransform3DScale(t, CGFloat(s), CGFloat(s), 1)
    return t
  }

  /// mpv draws geometry `g`; `shown` is what the screen shows meanwhile (the layer transform
  /// makes up the difference), for the subtitles. By default the screen shows `g` itself.
  private func isaSetMPVGeometry(_ g: ISAFillGeometry, shown: ISAFillGeometry? = nil) {
    let state = info.isaBlackBars
    mpv.setDouble(MPVOption.Video.videoZoom, log2(g.zoom), level: .verbose)
    mpv.setDouble(MPVOption.Video.videoPanX, g.panX, level: .verbose)
    mpv.setDouble(MPVOption.Video.videoPanY, g.panY, level: .verbose)
    state.fill.mpvGeometry = g
    isaPlaceSubtitles(drawn: g, shown: shown ?? g)
  }

  // MARK: Subtitles

  /// Subtitles are drawn by mpv into the picture it draws, at the bottom of the part of the frame
  /// that is on screen, sized by that part's height (mpv-subtitle-crop-fix.patch). The layer
  /// transform then scales and moves them with the picture. So that they keep exactly the size and
  /// place they have on the normal picture, whatever the zoom and during the move, mpv is given:
  /// - sub-scale = the user's size × (normal picture height) / (drawn part's height × layer scale)
  /// - sub-pos (a fraction, unlike the whole-number margin) that puts the line where it belongs:
  ///   the user's gap above the bottom of what is on screen.
  private func isaPlaceSubtitles(drawn b: ISAFillGeometry, shown g: ISAFillGeometry) {
    let state = info.isaBlackBars
    // The user's own size and position (what they set, without our correction).
    let userScale = state.fill.userSubScale ?? mpv.getDouble(MPVOption.Subtitles.subScale)
    let userPos = state.fill.userSubPos ?? mpv.getDouble(MPVOption.Subtitles.subPos)
    let lift = state.fill.lift
    if b == .normal && g == .normal && lift == 0 {
      if state.fill.userSubScale != nil { isaSetSubtitleOption(MPVOption.Subtitles.subScale, userScale) }
      if state.fill.userSubPos != nil { isaSetSubtitleOption(MPVOption.Subtitles.subPos, userPos) }
      state.fill.subtitleZoom = 1
      state.fill.userSubScale = nil
      state.fill.userSubPos = nil
      return
    }
    guard let v = isaViewPixels(), let f = isaFrameSize(), let (s, _, dy) = isaLayerMapping(g, base: b) else { return }
    let fit = min(v.w / f.w, v.h / f.h)
    // The frame's top and bottom on screen for a geometry, clipped to the view.
    func visible(_ x: ISAFillGeometry) -> (top: Double, bottom: Double) {
      let h = x.zoom * fit * f.h
      let centre = v.h / 2 + x.panY * h
      return (max(0, centre - h / 2), min(v.h, centre + h / 2))
    }
    let n = visible(.normal), drawn = visible(b), shownPart = visible(g)
    let hN = n.bottom - n.top, hB = drawn.bottom - drawn.top
    guard hN > 1, hB > 1, s > 0 else { return }
    let margin = mpv.getDouble(MPVOption.Subtitles.subMarginY)
    let lineUp = (100 - userPos) / 100
    let factor = (hB * s) / hN
    // On the normal picture the line's bottom sits the margin above the frame's bottom (lifted by
    // the user's sub-pos); keep that gap from the bottom of what is on screen now. The margin
    // grows and shrinks with the subtitle size (libass scales it with the font), measured: at
    // sub-scale 0.77 the line sat 15 px lower.
    let gapN = margin * userScale * hN / 720
    var wantedY = (shownPart.bottom - gapN) - (shownPart.bottom - gapN - shownPart.top) * lineUp
    // While the playback bar shows, a line that would touch it moves up above it.
    if lift > 0, mainWindow.videoView.bounds.height > 0 {
      let clear = v.h * (1 - state.fill.barTop / Double(mainWindow.videoView.bounds.height))
      wantedY += (max(shownPart.top, min(wantedY, clear)) - wantedY) * lift
    }
    // In mpv's own picture, before the layer transform.
    let drawnY = (wantedY - dy) / s
    let floor = drawn.bottom - margin * (userScale / factor) * hB / 720
    let span = floor - drawn.top
    guard span > 1 else { return }
    let line = (floor - drawnY) / span
    let pos = max(0, min(150, 100 - 100 * line))
    state.fill.userSubScale = userScale
    state.fill.userSubPos = userPos
    isaSetSubtitleOption(MPVOption.Subtitles.subScale, userScale / factor)
    isaSetSubtitleOption(MPVOption.Subtitles.subPos, pos)
    state.fill.subtitleZoom = factor
    PlayerCore.isaZoomLog(String(format: "subs drawn %.4f shown %.4f s %.4f pos %.3f scale %.4f", b.zoom, g.zoom, s, pos, userScale / factor))
  }

  /// The playback bar came, went or changed its height: subtitles glide above it and back.
  /// `barTop`: the lowest place for a line, in points above the bottom of the video view; nil: no bar.
  func isaLiftSubtitles(above barTop: Double?) {
    let state = info.isaBlackBars
    let goal: Double = barTop != nil && isaSubtitlesShown && info.state.active ? 1 : 0
    let moved = goal == 1 && abs(state.fill.barTop - barTop!) > 0.5
    if moved { state.fill.barTop = barTop! }
    if goal == state.fill.liftGoal {
      if moved && state.fill.lift > 0 && state.fill.liftTimer == nil { isaPlaceLiftedSubtitles() }
      return
    }
    state.fill.liftGoal = goal
    state.fill.liftTimer?.invalidate()
    let from = state.fill.lift, began = CACurrentMediaTime()
    let duration = AccessibilityPreferences.adjustedDuration(0.22)
    let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
      guard let self else { timer.invalidate(); return }
      let t = duration > 0 ? min(1, (CACurrentMediaTime() - began) / duration) : 1
      self.info.isaBlackBars.fill.lift = from + (goal - from) * (1 - pow(1 - t, 3))
      if t >= 1 {
        timer.invalidate()
        self.info.isaBlackBars.fill.lift = goal
        self.info.isaBlackBars.fill.liftTimer = nil
      }
      self.isaPlaceLiftedSubtitles()
    }
    state.fill.liftTimer = timer
    RunLoop.main.add(timer, forMode: .common)
  }

  private func isaPlaceLiftedSubtitles() {
    let fill = info.isaBlackBars.fill
    // A running zoom places the subtitles with each of its own steps.
    guard fill.timer == nil, info.state.active else { return }
    isaPlaceSubtitles(drawn: fill.mpvGeometry, shown: fill.current)
  }

  /// The subtitle position the user chose (mpv's value without our corrections).
  var isaUserSubPos: Double { info.isaBlackBars.fill.userSubPos ?? mpv.getDouble(MPVOption.Subtitles.subPos) }

  private func isaSetSubtitleOption(_ name: String, _ value: Double) {
    info.isaBlackBars.fill.subEchoUntil = CACurrentMediaTime() + 0.5
    mpv.setDouble(name, value, level: .verbose)
  }

  /// The subtitle size the user chose (mpv's value without the zoom correction).
  var isaUserSubScale: Double { info.isaBlackBars.fill.userSubScale ?? mpv.getDouble(MPVOption.Subtitles.subScale) }

  /// The user changed the subtitle size or position while they are corrected for the zoom:
  /// keep it as theirs and correct it again. False when no correction is on (set it directly).
  func isaSetUserSubtitle(scale: Double? = nil, pos: Double? = nil) -> Bool {
    let state = info.isaBlackBars
    guard state.fill.userSubScale != nil else { return false }
    if let scale { state.fill.userSubScale = scale }
    if let pos { state.fill.userSubPos = pos }
    isaPlaceSubtitles(drawn: state.fill.mpvGeometry, shown: state.fill.current)
    if scale != nil { postNotification(.isaSubScaleChanged) }
    return true
  }

  /// Our own subtitle corrections, not the user's: no on-screen message for them.
  var isaSubtitleEcho: Bool { CACurrentMediaTime() < info.isaBlackBars.fill.subEchoUntil }

  /// Subtitles are on screen (a track chosen and shown): only then are zoom steps drawn in step
  /// with the subtitle correction.
  private var isaSubtitlesShown: Bool {
    info.sid != 0 && info.isSubVisible
  }

  // MARK: Moving

  /// Fill (true) or back to normal (false). Animated: grows or shrinks smoothly from wherever the
  /// picture is now, also reversing a move still running. Ends the user's own zoom.
  func isaFill(_ on: Bool, animated: Bool) {
    isaFillObserveView()
    let state = info.isaBlackBars
    state.fill.target = on ? 1 : 0
    state.fill.customZoom = nil
    state.fill.follow = false
    guard animated, isaCanAnimate else {
      isaFillSettle()
      return
    }
    isaFillStartSegment()
  }

  private var isaCanAnimate: Bool {
    info.state.active && mainWindow.loaded && !isInMiniPlayer
      && isaFrameSize() != nil && isaViewPixels() != nil
      && UserDefaults.standard.object(forKey: "isaSmoothZoom") as? Bool ?? true
  }

  /// The right fill size changed (the picture's real area was measured): glide there.
  func isaFillRetarget() {
    let state = info.isaBlackBars
    guard isaZoomActive else { return }
    let goal = isaGoalGeometry()
    if state.fill.timer == nil && goal == state.fill.current { return }
    PlayerCore.isaZoomLog("retarget zoom \(goal.zoom)")
    if info.state.active, mainWindow.loaded, !isInMiniPlayer { isaFillStartSegment() } else { isaFillSettle() }
  }

  /// Back to the normal picture at once, no transform (a new file, the player closing).
  func isaFillReset() {
    let state = info.isaBlackBars
    state.fill.timer?.invalidate()
    state.fill.timer = nil
    mainWindow.videoView.videoLayer.isaEndSteps(nil)
    state.fill.handoverQueuedAt = nil
    mainWindow.videoView.videoLayer.isaResetZoomTransform()
    state.fill.target = 0
    state.fill.customZoom = nil
    state.fill.follow = false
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
    mainWindow.videoView.videoLayer.isaEndSteps(nil)
    state.fill.handoverQueuedAt = nil
    state.fill.follow = false
    let goal = isaGoalGeometry()
    mainWindow.videoView.videoLayer.isaResetZoomTransform()
    state.fill.current = goal
    isaSetMPVGeometry(goal)
    mainWindow.videoView.videoLayer.update(force: true)
    isaRedrawBlendedSubtitles()
  }

  /// What mpv draws covers everything geometry `g` shows (mpv draws only the part of the frame
  /// that is on screen, so a zoomed picture can't be shrunk by the layer without black edges).
  private func isaCovers(_ base: ISAFillGeometry, _ g: ISAFillGeometry) -> Bool {
    if base == .normal { return true }
    guard g.zoom >= base.zoom - 1e-9, let v = isaViewPixels(), let f = isaFrameSize() else { return false }
    let fit = min(v.w / f.w, v.h / f.h)
    // The part of the frame on screen, in frame pixels around the frame's centre.
    func part(_ x: ISAFillGeometry) -> (x0: Double, x1: Double, y0: Double, y1: Double) {
      let k = x.zoom * fit
      let cx = -x.panX * f.w, cy = -x.panY * f.h
      return (max(-f.w / 2, cx - v.w / 2 / k), min(f.w / 2, cx + v.w / 2 / k),
              max(-f.h / 2, cy - v.h / 2 / k), min(f.h / 2, cy + v.h / 2 / k))
    }
    let a = part(base), b = part(g)
    return b.x0 >= a.x0 - 0.5 && b.x1 <= a.x1 + 0.5 && b.y0 >= a.y0 - 0.5 && b.y1 <= a.y1 + 0.5
  }

  /// mpv goes back to drawing the normal picture and the layer shows `current` (one frame, at once).
  private func isaHandToLayer() {
    let state = info.isaBlackBars, layer = mainWindow.videoView.videoLayer
    let now = state.fill.current
    layer.isaHoldDrawing(true)
    isaSetMPVGeometry(.normal, shown: now)
    // Queued before drawing is let go, so no draw shows mpv's new picture without it.
    layer.isaQueueHandover(isaFillTransform(now))
    state.fill.handoverQueuedAt = CACurrentMediaTime()
    PlayerCore.isaZoomLog("handover to layer at zoom \(now.zoom)")
  }

  private func isaFillStartSegment() {
    let state = info.isaBlackBars
    if state.fill.timer == nil { state.fill.frame = nil; _ = isaFrameSize() }
    let goal = isaGoalGeometry()
    // The layer moves the picture mpv draws. Growing from a zoomed picture can keep it; anything
    // else needs mpv back at the normal picture first (hand-over: same picture, one frame).
    if state.fill.mpvGeometry != .normal, state.fill.handoverQueuedAt == nil,
       !(isaCovers(state.fill.mpvGeometry, goal) && isaCovers(state.fill.mpvGeometry, state.fill.current)) {
      isaHandToLayer()
    }
    state.fill.segmentStart = state.fill.current
    state.fill.segmentBegan = 0
    // A full move takes half a second; part of one (reversing half-way) takes its part.
    let span = abs(log2(goal.zoom) - log2(state.fill.current.zoom))
    let full = max(abs(log2(isaFilledGeometry().zoom)), 0.01)
    state.fill.segmentDuration = max(0.2, 0.5 * min(1, span / full))
    if state.fill.timer != nil { return }
    state.fill.lastStep = 0
    let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] timer in
      guard let self, self.info.isaBlackBars.fill.timer === timer else { timer.invalidate(); return }
      self.isaFillStep()
    }
    state.fill.timer = timer
    PlayerCore.isaZoomLog("move start target \(state.fill.target) zoom \(goal.zoom)")
    RunLoop.main.add(timer, forMode: .common)
  }

  private func isaFillStep() {
    let state = info.isaBlackBars
    let layer = mainWindow.videoView.videoLayer
    guard info.state.active else { isaFillSettle(); return }
    let now = CACurrentMediaTime()
    // Wait for the hand-over frame to be on screen (at most 0.6 s).
    if let queued = state.fill.handoverQueuedAt {
      if layer.isaHandoverPending {
        guard now - queued > 0.6 else { return }
        // Not drawn in time (no frame came): show the transform now and go on. mpv already has
        // the matching settings, so at worst one frame shows them a moment apart.
        PlayerCore.isaZoomLog("handover late: forced")
        layer.isaForceHandover()
      }
      state.fill.handoverQueuedAt = nil
      if state.fill.mpvGeometry == state.fill.current, state.fill.mpvGeometry != .normal,
         state.fill.mpvGeometry == isaGoalGeometry() {
        // The resting hand-over at the end of a move was drawn: done.
        state.fill.timer?.invalidate()
        state.fill.timer = nil
        layer.isaEndSteps(nil)
        state.fill.follow = false
        PlayerCore.isaZoomLog("move done zoom \(state.fill.mpvGeometry.zoom)")
        isaRedrawBlendedSubtitles()
        return
      }
    }
    // The end is worked out again on every step, so it stays right while the view changes size.
    let goal = isaGoalGeometry()
    let g: ISAFillGeometry
    var arrived: Bool
    if state.fill.follow {
      // Follow a target that keeps changing: close a fixed share of the distance per second
      // (a soft, steady glide that never restarts from zero speed).
      let dt = state.fill.lastStep == 0 ? 1.0 / 120 : min(0.05, now - state.fill.lastStep)
      let a = 1 - exp(-dt / 0.085)
      let c = state.fill.current
      let lz = Foundation.log(c.zoom) + (Foundation.log(goal.zoom) - Foundation.log(c.zoom)) * a
      var next = ISAFillGeometry(zoom: exp(lz), panX: c.panX + (goal.panX - c.panX) * a,
                                 panY: c.panY + (goal.panY - c.panY) * a)
      arrived = abs(Foundation.log(next.zoom) - Foundation.log(goal.zoom)) < 0.0015
        && abs(next.panX - goal.panX) < 0.0005 && abs(next.panY - goal.panY) < 0.0005
      if arrived { next = goal }
      g = next
    } else {
      if state.fill.segmentBegan == 0 { state.fill.segmentBegan = now }
      let t = min(1, (now - state.fill.segmentBegan) / state.fill.segmentDuration)
      let e = 0.5 - 0.5 * cos(Double.pi * t)
      let a = state.fill.segmentStart
      // Zoom moves evenly in log space (a camera zoom), the centre in a straight line.
      g = t < 1 ? ISAFillGeometry(zoom: exp(Foundation.log(a.zoom) + (Foundation.log(goal.zoom) - Foundation.log(a.zoom)) * e),
                                  panX: a.panX + (goal.panX - a.panX) * e,
                                  panY: a.panY + (goal.panY - a.panY) * e) : goal
      arrived = t >= 1
    }
    state.fill.lastStep = now
    // Shrinking below what mpv draws: mpv goes back to the normal picture first.
    if state.fill.mpvGeometry != .normal, !isaCovers(state.fill.mpvGeometry, g) {
      isaHandToLayer()
      return
    }
    state.fill.current = g
    if !arrived {
      isaShowStep(g)
      return
    }
    if goal == state.fill.mpvGeometry {
      // Already drawn by mpv (e.g. back to normal): just drop the transform, with the subtitles
      // back to the user's own settings.
      if !layer.isaTryStep(CATransform3DIdentity, setSubtitles: { isaPlaceSubtitles(drawn: goal, shown: goal) }) {
        isaPlaceSubtitles(drawn: goal, shown: goal)
      }
      layer.isaEndSteps(CATransform3DIdentity)
      state.fill.timer?.invalidate()
      state.fill.timer = nil
      state.fill.follow = false
      PlayerCore.isaZoomLog("move done zoom \(goal.zoom)")
      isaRedrawBlendedSubtitles()
      return
    }
    // At rest: mpv draws it and the transform goes back to none on the same frame.
    layer.isaHoldDrawing(true)
    isaSetMPVGeometry(goal)
    // Queued before drawing is let go, so no draw shows mpv's new picture without it.
    layer.isaQueueHandover(CATransform3DIdentity)
    state.fill.handoverQueuedAt = now
  }

  /// Show geometry `g` through the layer. With subtitles on screen they are set for this step and
  /// the transform is shown with the picture mpv draws with them.
  private func isaShowStep(_ g: ISAFillGeometry) {
    let state = info.isaBlackBars, layer = mainWindow.videoView.videoLayer
    let t = isaFillTransform(g)
    if isaSubtitlesShown {
      // Busy drawing: this step is skipped and the next refresh's step shows the move.
      _ = layer.isaTryStep(t) { isaPlaceSubtitles(drawn: state.fill.mpvGeometry, shown: g) }
    } else {
      CATransaction.begin(); CATransaction.setDisableActions(true)
      layer.transform = t
      CATransaction.commit()
    }
  }

  // MARK: The user's zoom

  static let isaMaxZoom = 4.0

  /// The zoom now (times the normal picture) and where it is going.
  var isaZoomNow: Double { info.isaBlackBars.fill.current.zoom }
  var isaZoomGoal: Double { isaGoalGeometry().zoom }
  /// The zoom at which the picture just fills the screen.
  var isaFillZoom: Double { isaFilledGeometry().zoom }

  /// Zoom to `m` times the normal picture, gliding there (a new call while moving changes where
  /// it goes). Close to the fill size it becomes Fill screen; at 1 the normal picture.
  func isaSetZoom(_ m: Double) {
    guard info.state.active, !isInMiniPlayer else { return }
    isaFillObserveView()
    let state = info.isaBlackBars
    let fill = isaFilledGeometry().zoom
    let z = max(1, min(PlayerCore.isaMaxZoom, m))
    let wasFilled = state.enabled
    if abs(Foundation.log(z) - Foundation.log(fill)) < 0.012 && fill > 1.0001 {
      state.fill.customZoom = nil
      state.fill.target = 1
      state.enabled = true
    } else if z <= 1.0005 {
      state.fill.customZoom = nil
      state.fill.target = 0
      state.enabled = false
    } else {
      state.fill.customZoom = z
      state.fill.target = 0
      state.enabled = false
    }
    if wasFilled != state.enabled { state.generation += 1 }
    mainWindow.isaUpdateBlackBarsButton()
    guard isaCanAnimate else { isaFillSettle(); return }
    state.fill.follow = true
    isaFillStartSegment()
  }

  /// One zoom step in (+1) or out (−1), from where the zoom is going; stops at the fill size on
  /// the way.
  func isaZoomStep(_ direction: Int) {
    guard info.state.active else { return }
    let from = isaZoomGoal
    var to = from * pow(2, Double(direction) / 6)
    let fill = isaFillZoom
    if fill > 1.0001 {
      if direction > 0, from < fill * 0.995, to > fill { to = fill }
      if direction < 0, from > fill * 1.005, to < fill { to = fill }
    }
    isaSetZoom(to)
    isaShowZoomOSD(to)
  }

  /// The mouse wheel (or trackpad) over the Fill screen button. `amount`: positive zooms in.
  /// `precise`: trackpad points rather than wheel notches.
  func isaZoomScroll(_ amount: Double, precise: Bool) {
    guard info.state.active, amount != 0 else { return }
    let from = isaZoomGoal
    var to = from * exp(amount * (precise ? 0.0045 : 0.07))
    let fill = isaFillZoom
    // A soft stop at the fill size: a wheel turn that crosses it rests there first.
    if fill > 1.0001, (from < fill * 0.998 && to > fill) || (from > fill * 1.002 && to < fill) { to = fill }
    isaSetZoom(to)
    isaShowZoomOSD(to)
  }

  func isaShowZoomOSD(_ m: Double) {
    let z = max(1, min(PlayerCore.isaMaxZoom, m))
    let fill = isaFillZoom
    let text: String
    if abs(Foundation.log(z) - Foundation.log(fill)) < 0.012 && fill > 1.0001 { text = "Zoom: Fill screen" }
    else if z <= 1.0005 { text = "Zoom: Normal" }
    else { text = "Zoom: \(Int((z * 100).rounded()))%" }
    sendOSD(.custom(text))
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
    guard isaZoomActive, state.fill.timer == nil, info.state.active else { return }
    let goal = isaGoalGeometry()
    state.fill.current = goal
    // Also when the geometry is the same: the subtitles depend on the view's size.
    isaSetMPVGeometry(goal)
  }
}

// MARK: - Zoom keys

/// The keys that zoom in and out (+ and − unless changed in the control bar's Settings panel).
/// Kept as mpv key names (normalized, e.g. "PLUS", "-", "Ctrl+z"), like key bindings.
enum ISAZoomKeys {
  static let defaultIn = "PLUS", defaultOut = "-"
  private static let inName = "isaZoomInKey", outName = "isaZoomOutKey"

  static var zoomIn: String {
    get { UserDefaults.standard.string(forKey: inName) ?? defaultIn }
    set { UserDefaults.standard.set(newValue, forKey: inName) }
  }
  static var zoomOut: String {
    get { UserDefaults.standard.string(forKey: outName) ?? defaultOut }
    set { UserDefaults.standard.set(newValue, forKey: outName) }
  }

  static func key(for event: NSEvent) -> String {
    KeyCodeHelper.normalizeMpv(KeyCodeHelper.mpvKeyCode(from: event))
  }

  /// +1 (zoom in), −1 (zoom out) or nil for any other key.
  static func direction(for event: NSEvent) -> Int? {
    let k = key(for: event)
    guard !k.isEmpty else { return nil }
    if k == zoomIn { return 1 }
    if k == zoomOut { return -1 }
    // "+" is Shift and "=" on most keyboards: "=" alone zooms in too while + is the key.
    if zoomIn == defaultIn, k == "=" { return 1 }
    return nil
  }

  /// How a key is shown to the user.
  static func display(_ key: String) -> String {
    switch key {
    case "PLUS": return "+"
    case "-": return "−"
    case "SPACE": return "Space"
    case "SHARP": return "#"
    default:
      return key.replacingOccurrences(of: "Meta+", with: "⌘").replacingOccurrences(of: "Ctrl+", with: "⌃")
        .replacingOccurrences(of: "Alt+", with: "⌥").replacingOccurrences(of: "Shift+", with: "⇧")
        .replacingOccurrences(of: "PLUS", with: "+")
    }
  }
}

extension PlayerCore {
  /// A zoom key: zoom one step. True when the key was one of them.
  func isaHandleZoomKey(_ event: NSEvent) -> Bool {
    guard info.state.active, !isInMiniPlayer, let d = ISAZoomKeys.direction(for: event) else { return false }
    isaZoomStep(d)
    return true
  }
}
