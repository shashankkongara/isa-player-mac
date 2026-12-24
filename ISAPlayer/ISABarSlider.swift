//
//  ISABarSlider.swift
//  ISA Player
//
//  The playback bar's seek bar and volume slider.
//

import Cocoa

// MARK: - Slider (seek bar and volume)

final class ISABarSlider: NSView {
  // The bar is drawn with Core Animation layers, and every movement (the knob gliding to a clicked
  // spot, the bar thickening under the mouse, the knob swelling while held, the ring on release)
  // is a layer animation. Those run in the system's compositor at the screen's own refresh rate,
  // so they stay smooth even when the app is briefly busy, e.g. while a seek waits on a network
  // drive. (The first version redrew from a timer on the main thread, which froze mid-glide when
  // a seek on ISA Mount held the main thread.)

  /// 0...1
  var value: Double = 0 { didSet { if value != oldValue { valueChanged() } } }
  /// Second, lighter fill (how much is buffered). 0...1
  var secondary: Double = 0 { didSet { if secondary != oldValue { layoutBar(duration: 0) } } }
  /// Tick marks (chapters), 0...1.
  var marks: [Double] = [] { didSet { if marks != oldValue { layoutBar(duration: 0) } } }
  /// Favorite scenes, 0...1: a start mark, an end mark and a thin line that joins them. `openScene`: start of one that has no end yet.
  var scenes: [ClosedRange<Double>] = [] { didSet { if scenes != oldValue { layoutScenes() } } }
  var openScene: Double? { didSet { if openScene != oldValue { layoutScenes() } } }
  struct SceneLook: Equatable {
    var art = ISASceneArt()
    /// Points per unit of the marks' drawings.
    var unit: CGFloat = 1
    /// Half the width of the knob: a mark under it shows only its head.
    var knob: CGFloat = 10
  }
  var sceneLook = SceneLook() { didSet { if sceneLook != oldValue { layoutScenes() } } }
  var trackHeight: CGFloat = 4 { didSet { if trackHeight != oldValue { styleLayers(); layoutBar(duration: 0) } } }
  /// The track thickens and the knob swells under the mouse (seek bar).
  var growsOnHover = true { didSet { styleLayers(); layoutBar(duration: 0) } }
  private(set) var hoverFraction: Double? { didSet { hoverChanged(oldValue) } }
  private(set) var isDragging = false

  /// Mouse over the bar (fraction) or gone (nil).
  var onHover: ((Double?) -> Void)?
  /// While dragging.
  var onDrag: ((Double) -> Void)?
  /// Click, or the end of a drag.
  var onCommit: ((Double) -> Void)?

  /// Room around the bar, inside this view, for the knob's glow and ring to draw into. The mouse
  /// only counts inside `band`.
  var bleed: CGFloat = 0 { didSet { if bleed != oldValue { updateTrackingAreas(); layoutBar(duration: 0) } } }
  private var inset: CGFloat { 1 + bleed }
  var band: NSRect { bounds.insetBy(dx: bleed, dy: bleed) }
  /// `band` in the superview's coordinates.
  var bandFrame: NSRect { frame.insetBy(dx: bleed, dy: bleed) }

  struct Skin: Equatable {
    var palette = ISABarPalette.brightBlue
    /// Track colour: white on the film and dark panels, dark on a light panel.
    var ink: NSColor = .white
    var trackAlpha: CGFloat = 0.26
    var bufferedAlpha: CGFloat = 0.26
    var knob: CGFloat = 16
    /// Soft ring around the knob, and the glow of the knob and the played part.
    var ringWidth: CGFloat = 0
    var glowAlpha: CGFloat = 0
    var glowRadius: CGFloat = 0
    /// Empty space between two chapters; 0 = no chapters shown.
    var chapterGap: CGFloat = 0
    /// A light running along the played part.
    var moving = false
  }
  var skin = Skin() {
    didSet {
      guard skin != oldValue else { return }
      styleLayers()
      layoutBar(duration: 0)
    }
  }

  static var animationsOn: Bool { UserDefaults.standard.object(forKey: "isaBarAnimations") as? Bool ?? true }

  /// Track, buffered, hover and played parts; cut into chapters by `chapterMask`.
  /// Everything but the seconds of a skip; hidden while a character theme draws the bar.
  private let art = CALayer()
  var drawnByTheme = false { didSet { art.isHidden = drawnByTheme } }
  private let lane = CALayer()
  private let chapterMask = CAShapeLayer()
  private let track = CALayer()
  private let buffered = CALayer()
  private let hoverFill = CALayer()
  /// The played part: a window of growing width onto `paint`, which holds one gradient per chapter.
  private let played = CALayer()
  private let paint = CALayer()
  private var gradients: [CAGradientLayer] = []
  private let shimmer = CAGradientLayer()
  /// Soft light under the played part and around the knob (pictures drawn once).
  private let barGlow = CALayer()
  private let knobGlow = CALayer()
  private let knob = CALayer()
  private let glow = CALayer()
  private let core = CALayer()
  private let ring = CAShapeLayer()

  /// Outside `art`: also shown with a character theme. The marks stand in front of the knob.
  private let sceneLines = CALayer()
  private let sceneMarks = CALayer()

  /// Where the knob is drawn (it lags `value` only while gliding).
  private var shown: Double = 0
  /// Pointer held down and actually moved: the knob follows it directly. A plain click instead
  /// glides the knob from where it was to the clicked spot.
  private var dragMoved = false
  private var dragStartX: CGFloat = 0
  private var grown: Bool { growsOnHover && (hoverFraction != nil || isDragging) }

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.masksToBounds = false
    for l in [track, buffered, hoverFill, played] { lane.addSublayer(l) }
    layer?.addSublayer(art)
    layer?.addSublayer(sceneLines)
    layer?.addSublayer(sceneMarks)
    for l in [barGlow, lane, ring, glow, knobGlow, knob] { art.addSublayer(l) }
    played.masksToBounds = true
    played.addSublayer(paint)
    played.addSublayer(shimmer)
    paint.anchorPoint = .zero
    shimmer.anchorPoint = .zero
    shimmer.startPoint = CGPoint(x: 0, y: 0.5)
    shimmer.endPoint = CGPoint(x: 1, y: 0.5)
    shimmer.colors = [NSColor(white: 1, alpha: 0).cgColor, NSColor(white: 1, alpha: 0.38).cgColor, NSColor(white: 1, alpha: 0).cgColor]
    knob.addSublayer(core)
    ring.fillColor = nil
    ring.opacity = 0
    knob.shadowColor = NSColor.black.cgColor
    knob.shadowOpacity = 0.5
    knob.shadowRadius = 3
    knob.shadowOffset = .zero
    styleLayers()
  }

  required init?(coder: NSCoder) { fatalError() }

  private func styleLayers() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    let p = skin.palette
    track.backgroundColor = skin.ink.withAlphaComponent(skin.trackAlpha).cgColor
    buffered.backgroundColor = skin.ink.withAlphaComponent(skin.bufferedAlpha).cgColor
    hoverFill.backgroundColor = skin.ink.withAlphaComponent(0.25).cgColor
    for g in gradients { paint(g) }
    knob.backgroundColor = NSColor.white.cgColor
    glow.backgroundColor = p.mid.withAlphaComponent(0.3).cgColor
    glow.opacity = 0
    core.backgroundColor = p.mid.cgColor
    core.opacity = 0
    ring.strokeColor = p.light.cgColor
    let strength = Float(min(1, skin.glowAlpha))
    barGlow.opacity = strength
    barGlow.isHidden = strength < 0.01
    knobGlow.opacity = 1
    knobGlow.isHidden = strength < 0.01 && skin.ringWidth < 0.5
    if skin.glowRadius > 0.5 {
      let h = max(2, trackHeight)
      barGlow.contents = ISABarSlider.softCapsule(height: h, blur: skin.glowRadius, color: p.mid)
      barGlow.contentsCenter = CGRect(x: 0.49, y: 0, width: 0.02, height: 1)
    } else {
      barGlow.contents = nil
    }
    knobGlow.contents = ISABarSlider.softRing(knob: skin.knob, ring: skin.ringWidth, blur: skin.glowRadius * 1.3, palette: p,
                                              glow: CGFloat(strength))
    CATransaction.commit()
    updateShimmer()
  }

  private func paint(_ g: CAGradientLayer) {
    let p = skin.palette
    g.startPoint = CGPoint(x: 0, y: 0.5)
    g.endPoint = CGPoint(x: 1, y: 0.5)
    g.colors = [p.light.cgColor, p.mid.cgColor, p.deep.cgColor]
    g.locations = [0, NSNumber(value: Double(p.midAt)), 1]
  }

  private static func context(_ w: CGFloat, _ h: CGFloat) -> CGContext? {
    let c = CGContext(data: nil, width: max(1, Int(ceil(w * 2))), height: max(1, Int(ceil(h * 2))), bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    c?.scaleBy(x: 2, y: 2)
    return c
  }

  /// Glow of a capsule `height` high, stretched to the played part's width by the layer.
  private static func softCapsule(height h: CGFloat, blur: CGFloat, color: NSColor) -> CGImage? {
    let room = blur * 1.5, w = 4 * (h + room)
    guard let c = context(w, h + 2 * room) else { return nil }
    let r = CGRect(x: room, y: room, width: w - 2 * room, height: h)
    c.setShadow(offset: .zero, blur: blur * 2, color: color.cgColor)
    c.setFillColor(color.cgColor)
    c.addPath(CGPath(roundedRect: r, cornerWidth: h / 2, cornerHeight: h / 2, transform: nil))
    c.fillPath()
    return c.makeImage()
  }

  /// The light around the knob: a see-through ring, then a soft fall-off.
  private static func softRing(knob: CGFloat, ring: CGFloat, blur: CGFloat, palette p: ISABarPalette, glow: CGFloat) -> CGImage? {
    let side = knob + 2 * (ring + blur * 1.5) + 2
    guard let c = context(side, side) else { return nil }
    let disc = CGRect(x: (side - knob) / 2, y: (side - knob) / 2, width: knob, height: knob)
    if glow > 0.01, blur > 0.5 {
      c.saveGState()
      c.setShadow(offset: .zero, blur: blur * 2, color: p.mid.withAlphaComponent(min(1, glow)).cgColor)
      c.setFillColor(p.mid.cgColor)
      c.fillEllipse(in: disc)
      c.restoreGState()
    }
    if ring > 0 {
      c.setFillColor(ISABarPalette.mix(p.light, p.mid, 0.3).withAlphaComponent(0.26).cgColor)
      c.fillEllipse(in: disc.insetBy(dx: -ring, dy: -ring))
    }
    return c.makeImage()
  }

  private func updateShimmer() {
    shimmer.removeAnimation(forKey: "run")
    shimmer.isHidden = !skin.moving
    guard skin.moving, ISABarSlider.animationsOn else { shimmer.isHidden = true; return }
    let run = CABasicAnimation(keyPath: "position.x")
    let light = shimmerWidth
    run.fromValue = -light
    run.toValue = max(540 * trackHeight / 6, bounds.width * 0.6)
    run.duration = 3.6
    run.repeatCount = .infinity
    run.isRemovedOnCompletion = false
    shimmer.add(run, forKey: "run")
  }

  private var shimmerWidth: CGFloat { 80 * trackHeight / 6 }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    let s = window?.backingScaleFactor ?? 2
    for l in [lane, track, buffered, hoverFill, played, knob, glow, core, ring, chapterMask] as [CALayer] { l.contentsScale = s }
    scenesDrawn = nil
    layoutScenes()
  }

  override func layout() {
    super.layout()
    layoutBar(duration: 0)
    updateShimmer()
  }

  // MARK: Geometry

  private var trackRect: NSRect {
    let h = trackHeight * (grown ? 1.5 : 1)
    return NSRect(x: inset, y: (bounds.height - h) / 2, width: max(1, bounds.width - 2 * inset), height: h)
  }

  private func x(for fraction: Double) -> CGFloat {
    let t = trackRect
    return t.minX + t.width * CGFloat(min(1, max(0, fraction)))
  }

  private func fillRect(_ fraction: Double) -> CGRect {
    let t = trackRect
    var r = t
    r.size.width = max(fraction > 0 ? t.height : 0, t.width * CGFloat(min(1, max(0, fraction))))
    return r
  }

  private var knobDiameter: CGFloat { skin.knob }

  /// Chapters as parts of the bar (0…1), or the whole bar.
  private var chapters: [ClosedRange<Double>] {
    guard skin.chapterGap > 0 else { return [0...1] }
    let width = Double(trackRect.width)
    var edges = [0.0]
    // Chapters closer together than a few points can't be told apart: they stay one piece.
    let least = Double(skin.chapterGap) * 3 / max(1, width)
    for m in marks.sorted() where m > edges.last! + least && m < 1 - least { edges.append(m) }
    edges.append(1)
    return zip(edges, edges.dropFirst()).map { $0...$1 }
  }

  private func chapterPath() -> CGPath {
    let t = trackRect, gap = skin.chapterGap, list = chapters
    let path = CGMutablePath()
    for (i, c) in list.enumerated() {
      let x0 = t.minX + t.width * CGFloat(c.lowerBound) + (i == 0 ? 0 : gap / 2)
      let x1 = t.minX + t.width * CGFloat(c.upperBound) - (i == list.count - 1 ? 0 : gap / 2)
      let r = CGRect(x: x0, y: t.minY, width: max(0.5, x1 - x0), height: t.height)
      let radius = min(r.width, r.height) / 2
      path.addRoundedRect(in: r, cornerWidth: radius, cornerHeight: radius)
    }
    return path
  }

  /// One gradient per chapter that has started; the last one ends at the playhead.
  private func layoutPaint() {
    let t = trackRect
    let parts = chapters.filter { $0.lowerBound <= shown || $0.lowerBound == 0 }
    while gradients.count > parts.count { gradients.removeLast().removeFromSuperlayer() }
    while gradients.count < parts.count { let g = CAGradientLayer(); paint(g); paint.addSublayer(g); gradients.append(g) }
    for (g, c) in zip(gradients, parts) {
      let end = min(c.upperBound, max(shown, c.lowerBound))
      g.frame = CGRect(x: t.width * CGFloat(c.lowerBound), y: 0, width: max(t.height, t.width * CGFloat(end - c.lowerBound)), height: t.height)
    }
  }

  /// Set every layer to the current state. `duration` 0: at once; otherwise animated.
  private func layoutBar(duration: CFTimeInterval) {
    CATransaction.begin()
    CATransaction.setDisableActions(duration == 0 || !ISABarSlider.animationsOn)
    CATransaction.setAnimationDuration(duration)
    CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
    let t = trackRect
    let radius = t.height / 2
    art.frame = bounds
    lane.frame = bounds
    for l in [track, buffered, hoverFill, played] { l.cornerRadius = radius }
    track.frame = t
    buffered.frame = fillRect(secondary)
    let hf = hoverFraction ?? 0
    hoverFill.frame = fillRect(max(hf, shown))
    hoverFill.opacity = growsOnHover && hoverFraction != nil && !isDragging && hf > shown ? 1 : 0
    played.frame = fillRect(shown)
    paint.bounds = CGRect(x: 0, y: 0, width: t.width, height: t.height)
    paint.position = .zero
    layoutPaint()
    shimmer.bounds = CGRect(x: 0, y: 0, width: shimmerWidth, height: t.height)
    let room = skin.glowRadius * 1.5
    barGlow.frame = fillRect(shown).insetBy(dx: -room, dy: -room)

    if skin.chapterGap > 0, chapters.count > 1 {
      let path = chapterPath()
      if duration > 0, ISABarSlider.animationsOn, let old = chapterMask.path {
        let a = CABasicAnimation(keyPath: "path")
        a.fromValue = old
        a.toValue = path
        a.duration = duration
        a.timingFunction = CAMediaTimingFunction(name: .easeOut)
        chapterMask.add(a, forKey: "path")
      }
      chapterMask.path = path
      if lane.mask == nil { lane.mask = chapterMask }
    } else if lane.mask != nil {
      lane.mask = nil
    }

    let d = knobDiameter
    knob.bounds = CGRect(x: 0, y: 0, width: d, height: d)
    knob.cornerRadius = d / 2
    knob.position = CGPoint(x: x(for: shown), y: bounds.midY)
    let pressed = isDragging && growsOnHover
    let knobScale: CGFloat = growsOnHover ? (pressed ? 1.3 : grown ? 1.12 : 1) : 1
    knob.transform = CATransform3DMakeScale(knobScale, knobScale, 1)
    let side = d + 2 * (skin.ringWidth + skin.glowRadius * 1.3 * 1.5) + 2
    knobGlow.bounds = CGRect(x: 0, y: 0, width: side, height: side)
    knobGlow.position = knob.position
    knobGlow.transform = knob.transform
    let c = d * 0.36
    core.frame = CGRect(x: (d - c) / 2, y: (d - c) / 2, width: c, height: c)
    core.cornerRadius = c / 2
    core.opacity = pressed ? 1 : 0
    let g = d * 1.9
    glow.bounds = CGRect(x: 0, y: 0, width: g, height: g)
    glow.cornerRadius = g / 2
    glow.position = knob.position
    glow.transform = CATransform3DMakeScale(pressed ? 1 : 0.5, pressed ? 1 : 0.5, 1)
    glow.opacity = pressed ? 1 : 0
    CATransaction.commit()
    layoutScenes()
  }

  // MARK: Favorite scenes

  private struct SceneMark { var x: CGFloat, end: Bool, first: Bool, part = ISASceneArt.Part.whole }
  private struct ScenesDrawn: Equatable {
    var scenes: [ClosedRange<Double>], open: Double?, marks: [String], look: SceneLook, size: NSSize
  }
  private var scenesDrawn: ScenesDrawn?
  /// What is on the bar now, by kind and time, so that a mark that stays is not drawn or moved again.
  private var markLayers: [String: CALayer] = [:]
  private var lineLayers: [String: CALayer] = [:]

  /// A scene is drawn at least this wide (units), so that both marks of a short scene of a long film can be told apart.
  private static let shortestScene: CGFloat = 5
  /// Width of a head (units).
  private static let headWidth: CGFloat = 10.5

  private func layoutScenes() {
    guard bounds.width > 1 else { return }
    let look = sceneLook, u = look.unit, t = trackRect, knobX = x(for: shown)
    func under(_ x: CGFloat) -> Bool { abs(x - knobX) < look.knob + 1.5 * u }
    var pairs: [(key: String, a: CGFloat, b: CGFloat)] = []
    var marks: [(key: String, mark: SceneMark)] = []
    if let open = openScene { marks.append(("s\(open)", SceneMark(x: x(for: open), end: false, first: true))) }
    // Many scenes: a line for each, and marks only on the one that is playing. A row of posts would look like a fence.
    let full = scenes.count <= 4
    for s in Set(scenes).sorted(by: { ($0.lowerBound, $0.upperBound) < ($1.lowerBound, $1.upperBound) }) {
      let a = min(x(for: s.lowerBound), t.maxX - Self.shortestScene * u), b = max(x(for: s.upperBound), a + Self.shortestScene * u)
      pairs.append(("\(s.lowerBound) \(s.upperBound)", a, b))
      guard full || s.contains(shown) else { continue }
      marks.append(("s\(s.lowerBound)", SceneMark(x: a, end: false, first: s == scenes.last)))
      marks.append(("e\(s.upperBound)", SceneMark(x: b, end: true, first: s == scenes.last)))
    }
    // Runs with every step of the playhead: nothing to do unless the knob came to a mark or left it.
    let now = ScenesDrawn(scenes: scenes, open: openScene, marks: marks.map { $0.key + (under($0.mark.x) ? "-" : "") }, look: look, size: bounds.size)
    guard now != scenesDrawn else { return }
    let sameBar = scenesDrawn.map { $0.look == look && $0.size == bounds.size } ?? false
    scenesDrawn = now

    // Two scenes with the same start or end share its mark.
    var seen: Set<String> = []
    marks = marks.filter { seen.insert($0.key).inserted }
    // Marks close together: one keeps its head, the other is only a post. The open scene and the one named last come first.
    var heads: [ClosedRange<CGFloat>] = []
    for i in marks.indices.sorted(by: { marks[$0].mark.first && !marks[$1].mark.first }) {
      let m = marks[i].mark, w = Self.headWidth * u, head = m.end ? m.x...(m.x + w) : (m.x - w)...m.x
      let free = !heads.contains { $0.lowerBound < head.upperBound - 0.5 && head.lowerBound < $0.upperBound - 0.5 }
      if free { heads.append(head) }
      marks[i].mark.part = !free ? .post : under(m.x) ? .head : .whole
    }

    let lively = ISABarButton.effectsOn && window != nil && sameBar
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    sceneLines.frame = bounds
    sceneMarks.frame = bounds
    drop(&lineLayers, except: Set(pairs.map(\.key)), lively: lively)
    drop(&markLayers, except: Set(marks.map(\.key)), lively: lively)
    let y = bounds.midY + (9.3 + look.art.lift) * u, thick = 1.8 * u
    for p in pairs {
      let isNew = lineLayers[p.key] == nil
      let l = lineLayers[p.key] ?? CALayer()
      if isNew { sceneLines.addSublayer(l); lineLayers[p.key] = l }
      l.anchorPoint = CGPoint(x: 0, y: 0)
      l.position = CGPoint(x: p.a, y: y)
      l.bounds = CGRect(x: 0, y: 0, width: p.b - p.a, height: thick)
      l.backgroundColor = look.art.line.cgColor
      l.borderColor = look.art.edge.cgColor
      l.borderWidth = 0.3 * u
      l.cornerRadius = thick / 2
      if isNew, lively {
        // Runs from the start to the end.
        let run = CABasicAnimation(keyPath: "bounds.size.width")
        run.fromValue = 0
        run.duration = 0.4
        run.timingFunction = CAMediaTimingFunction(name: .easeOut)
        l.add(run, forKey: "run")
      }
    }
    let pixels = window?.backingScaleFactor ?? 2, size = ISASceneArt.size, origin = ISASceneArt.origin
    for (key, m) in marks {
      let isNew = markLayers[key] == nil
      let l = markLayers[key] ?? CALayer()
      if isNew { sceneMarks.addSublayer(l); markLayers[key] = l }
      l.contentsScale = pixels
      l.contents = look.art.image(m.part, end: m.end, scale: u * pixels)
      l.anchorPoint = CGPoint(x: (m.end ? size.width - origin.x : origin.x) / size.width, y: (size.height - origin.y) / size.height)
      l.bounds = CGRect(x: 0, y: 0, width: size.width * u, height: size.height * u)
      l.position = CGPoint(x: m.x, y: bounds.midY)
      if isNew, lively { land(l, m, look) }
    }
    CATransaction.commit()
  }

  private func drop(_ layers: inout [String: CALayer], except keep: Set<String>, lively: Bool) {
    for (key, l) in layers where !keep.contains(key) {
      layers[key] = nil
      guard lively else { l.removeFromSuperlayer(); continue }
      l.opacity = 0
      let fade = CABasicAnimation(keyPath: "opacity")
      fade.fromValue = 1
      fade.duration = 0.5
      CATransaction.begin()
      CATransaction.setCompletionBlock { l.removeFromSuperlayer() }
      l.add(fade, forKey: "fade")
      CATransaction.commit()
    }
  }

  /// A new mark: the normal one springs up, a theme's is driven into the track and glows for a moment.
  private func land(_ l: CALayer, _ m: SceneMark, _ look: SceneLook) {
    let u = look.unit
    let move: CASpringAnimation
    if look.art.kind == .plain {
      move = CASpringAnimation(keyPath: "transform.scale")
      move.fromValue = 0.3
      move.damping = 13
    } else {
      move = CASpringAnimation(keyPath: "transform.translation.y")
      move.fromValue = 7 * u
      move.damping = 17
    }
    move.stiffness = 320
    move.duration = min(0.7, move.settlingDuration)
    let show = CABasicAnimation(keyPath: "opacity")
    show.fromValue = 0
    show.duration = 0.1
    l.add(move, forKey: "land")
    l.add(show, forKey: "show")
    l.shadowColor = look.art.line.cgColor
    l.shadowRadius = 3 * u
    l.shadowOffset = .zero
    let glow = CAKeyframeAnimation(keyPath: "shadowOpacity")
    glow.values = [0, 0.9, 0]
    glow.keyTimes = [0, 0.2, 1]
    glow.duration = 0.9
    l.add(glow, forKey: "glow")
  }

  // MARK: Changes

  private func hoverChanged(_ old: Double?) {
    // Thicken / thin out smoothly when the mouse arrives or leaves; follow it at once otherwise.
    let arriving = (old == nil) != (hoverFraction == nil)
    layoutBar(duration: arriving ? 0.16 : 0)
  }

  private func valueChanged() {
    if isDragging && dragMoved {
      shown = value
      layoutBar(duration: 0)
      return
    }
    let width = Double(bounds.width - 2 * inset)
    // A small correction while a glide is under way (the film landed a little off the clicked
    // spot, on its key frame): let the glide finish smoothly, then ease the last bit.
    if let target = glideTarget, abs(value - target) * width < 40 { return }
    let distance = abs(value - shown) * width
    guard ISABarSlider.animationsOn, window != nil, distance > 3 else {
      // Normal playback moves a pixel or less at a time.
      if glideTarget == nil { shown = value; layoutBar(duration: 0) }
      return
    }
    glide(to: value, distance: distance)
  }

  private var glideTarget: Double?

  /// Slide the knob and the coloured part from where they are on screen now to `target`.
  private func glide(to target: Double, distance: Double) {
    // Start from what is on screen, also if an earlier glide is still under way.
    let fromKnob = knob.presentation()?.position ?? knob.position
    let fromPlayed = played.presentation()?.bounds ?? played.bounds
    let fromPlayedPosition = played.presentation()?.position ?? played.position
    let fromHover = hoverFill.presentation()?.bounds ?? hoverFill.bounds
    let fromHoverPosition = hoverFill.presentation()?.position ?? hoverFill.position
    let fromGlow = glow.presentation()?.position ?? glow.position
    let fromBar = barGlow.presentation()?.bounds ?? barGlow.bounds
    let fromBarPosition = barGlow.presentation()?.position ?? barGlow.position
    shown = target
    glideTarget = target
    layoutBar(duration: 0)

    let duration = min(0.5, 0.26 + distance / 4500)
    // Quick off the mark, long gentle landing: reads as one smooth motion to the spot.
    let timing = CAMediaTimingFunction(controlPoints: 0.25, 0.1, 0.15, 1)
    func animate(_ layer: CALayer, _ key: String, from: Any) {
      let a = CABasicAnimation(keyPath: key)
      a.fromValue = from
      a.toValue = layer.value(forKeyPath: key)
      a.duration = duration
      a.timingFunction = timing
      layer.add(a, forKey: "glide." + key)
    }
    CATransaction.begin()
    CATransaction.setCompletionBlock { [weak self] in
      guard let self, self.glideTarget == target else { return }
      self.glideTarget = nil
      // Catch up with anything that arrived meanwhile.
      let rest = abs(self.value - self.shown) * Double(self.bounds.width - 2 * self.inset)
      if rest > 3, !(self.isDragging && self.dragMoved) {
        self.glide(to: self.value, distance: rest)
      } else if rest > 0 {
        self.shown = self.value
        self.layoutBar(duration: 0)
      }
    }
    animate(knob, "position", from: NSValue(point: fromKnob))
    animate(glow, "position", from: NSValue(point: fromGlow))
    animate(knobGlow, "position", from: NSValue(point: fromKnob))
    animate(barGlow, "bounds", from: NSValue(rect: fromBar))
    animate(barGlow, "position", from: NSValue(point: fromBarPosition))
    animate(played, "bounds", from: NSValue(rect: fromPlayed))
    animate(played, "position", from: NSValue(point: fromPlayedPosition))
    animate(hoverFill, "bounds", from: NSValue(rect: fromHover))
    animate(hoverFill, "position", from: NSValue(point: fromHoverPosition))
    CATransaction.commit()
  }

  /// Where the knob is on screen right now (0...1), mid-animation included. For tests.
  func presentedFraction() -> Double {
    let x = (knob.presentation() ?? knob).position.x
    let t = trackRect
    return Double((x - t.minX) / max(1, t.width))
  }

  /// A ring that spreads out from the spot just chosen.
  func pulse() { pulse(at: value, after: 0) }

  private func pulse(at fraction: Double, after delay: CFTimeInterval) {
    guard ISABarSlider.animationsOn, growsOnHover else { return }
    let d = max(knobDiameter, trackHeight * 4)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    ring.path = CGPath(ellipseIn: CGRect(x: -d / 2, y: -d / 2, width: d, height: d), transform: nil)
    ring.position = CGPoint(x: x(for: fraction), y: bounds.midY)
    ring.lineWidth = max(1, trackHeight * 0.5)
    CATransaction.commit()
    let grow = CABasicAnimation(keyPath: "transform.scale")
    grow.fromValue = 1
    grow.toValue = 2.6
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = 0.7
    fade.toValue = 0
    let group = CAAnimationGroup()
    group.animations = [grow, fade]
    group.duration = 0.55
    group.timingFunction = CAMediaTimingFunction(name: .easeOut)
    group.beginTime = delay > 0 ? ring.convertTime(CACurrentMediaTime(), from: nil) + delay : 0
    ring.add(group, forKey: "pulse")
  }

  // MARK: Skips

  private let ghosts = CAReplicatorLayer()
  private let ghost = CALayer()
  private let jumpText = CATextLayer()
  private var lastJump: (seconds: Int, at: CFTimeInterval) = (0, 0)

  /// A skip: the knob leaps from where it was to its new place with a trail behind it, lands with a
  /// small bounce and a ring, and the seconds float beside it. Set `value` right after this call.
  func leap(to target: Double, seconds: Int) {
    guard ISABarButton.effectsOn, window != nil, !isHiddenOrHasHiddenAncestor, seconds != 0 else { return }
    let now = CACurrentMediaTime(), d = knobDiameter, height = d * 1.15, time = 0.42
    // Quick skips one after the other count up: +15, +30, +45.
    let total = now - lastJump.at < 0.9 && (lastJump.seconds > 0) == (seconds > 0) ? lastJump.seconds + seconds : seconds
    lastJump = (total, now)
    let x0 = (knob.presentation() ?? knob).position.x, x1 = x(for: target), y = bounds.midY

    let hop = CAKeyframeAnimation(keyPath: "transform.translation.y")
    hop.values = [0, height, 0, height * 0.24, 0]
    hop.keyTimes = [0, 0.32, 0.66, 0.83, 1]
    hop.timingFunctions = [.easeOut, .easeIn, .easeOut, .easeIn].map { CAMediaTimingFunction(name: $0) }
    hop.duration = time / 0.66
    // On a long film the seconds are only a few points: leap further in that direction and spring back.
    let extra = max(0, d * 1.5 - abs(x1 - x0)) * (seconds > 0 ? 1 : -1)
    let reach = CAKeyframeAnimation(keyPath: "transform.translation.x")
    reach.values = [0, extra * 0.6, extra, extra * 0.35, 0]
    reach.keyTimes = hop.keyTimes
    reach.timingFunctions = [.linear, .linear, .easeInEaseOut, .easeOut].map { CAMediaTimingFunction(name: $0) }
    let leap = CAAnimationGroup()
    leap.animations = [hop, reach]
    leap.duration = hop.duration
    knob.add(leap, forKey: "leap")
    knobGlow.add(leap, forKey: "leap")

    CATransaction.begin()
    CATransaction.setDisableActions(true)
    if ghosts.superlayer == nil {
      ghosts.addSublayer(ghost)
      ghosts.instanceCount = 6
      ghosts.instanceDelay = 0.028
      ghosts.instanceAlphaOffset = -0.15
      art.insertSublayer(ghosts, below: knobGlow)
      jumpText.alignmentMode = .center
      jumpText.opacity = 0
      jumpText.actions = ["contents": NSNull(), "string": NSNull()]
      jumpText.shadowColor = NSColor.black.cgColor
      jumpText.shadowOpacity = 0.7
      jumpText.shadowRadius = 2
      jumpText.shadowOffset = .zero
      layer?.addSublayer(jumpText)
    }
    ghosts.frame = bounds
    let g = d * 0.8
    ghost.bounds = CGRect(x: 0, y: 0, width: g, height: g)
    ghost.cornerRadius = g / 2
    ghost.backgroundColor = skin.palette.light.cgColor
    ghost.opacity = 0
    ghost.position = CGPoint(x: x1, y: y)
    let font = NSFont.monospacedDigitSystemFont(ofSize: max(8, d * 0.86), weight: .bold)
    let text = NSAttributedString(string: "\(total > 0 ? "+" : "−")\(abs(total)) s", attributes: [.font: font, .foregroundColor: skin.ink])
    let size = text.size()
    jumpText.contentsScale = window?.backingScaleFactor ?? 2
    jumpText.string = text
    jumpText.bounds = CGRect(x: 0, y: 0, width: ceil(size.width) + 4, height: ceil(size.height))
    // On the side the knob goes to, inside the bar.
    let side = (d * 1.9 + size.width / 2) * (total > 0 ? 1 : -1)
    let wanted = x1 + side, edge = size.width / 2 + inset
    let tx = wanted < edge || wanted > bounds.width - edge ? x1 - side : wanted
    jumpText.position = CGPoint(x: tx, y: y + d * 1.05)
    CATransaction.commit()

    let path = CGMutablePath()
    path.move(to: CGPoint(x: x0, y: y))
    path.addQuadCurve(to: CGPoint(x: x1 + extra, y: y), control: CGPoint(x: (x0 + x1 + extra) / 2, y: y + 2 * height))
    let fly = CAKeyframeAnimation(keyPath: "position")
    fly.path = path
    fly.calculationMode = .paced
    let seen = CAKeyframeAnimation(keyPath: "opacity")
    seen.values = [0.75, 0.6, 0]
    let shrink = CABasicAnimation(keyPath: "transform.scale")
    shrink.fromValue = 1
    shrink.toValue = 0.35
    let trail = CAAnimationGroup()
    trail.animations = [fly, seen, shrink]
    trail.duration = time
    ghost.add(trail, forKey: "trail")

    let show = CAKeyframeAnimation(keyPath: "opacity")
    show.values = [0, 1, 1, 0]
    show.keyTimes = [0, 0.14, 0.65, 1]
    let rise = CABasicAnimation(keyPath: "transform.translation.y")
    rise.fromValue = -d * 0.3
    rise.toValue = d * 0.1
    rise.timingFunction = CAMediaTimingFunction(name: .easeOut)
    let word = CAAnimationGroup()
    word.animations = [show, rise]
    word.duration = 0.95
    jumpText.add(word, forKey: "word")
    pulse(at: target, after: hop.duration * 0.83)
  }

  /// For tests without a mouse (`isa-ui hover` / `press` / `release`).
  func simulate(hover: Double?, pressed: Bool) {
    let wasPressed = isDragging
    hoverFraction = hover
    isDragging = pressed && hover != nil
    dragMoved = false
    if isDragging, let hover { value = hover }
    layoutBar(duration: 0.12)
    if wasPressed, !isDragging, let hover { pulseAndCommit(hover) }
  }

  private func pulseAndCommit(_ f: Double) {
    onCommit?(f)
    pulse()
  }

  // MARK: Mouse

  func fraction(atWindowPoint p: NSPoint) -> Double {
    let x = convert(p, from: nil).x
    return Double(min(1, max(0, (x - inset) / max(1, bounds.width - 2 * inset))))
  }

  func xInWindow(for fraction: Double) -> CGFloat {
    convert(NSPoint(x: inset + CGFloat(fraction) * (bounds.width - 2 * inset), y: 0), to: nil).x
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let hit = super.hitTest(point) else { return nil }
    return hit === self && !band.contains(convert(point, from: superview)) ? nil : hit
  }

  override func updateTrackingAreas() {
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: band, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways],
                                   owner: self, userInfo: nil))
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }

  override func mouseEntered(with event: NSEvent) { hover(event) }
  override func mouseMoved(with event: NSEvent) { hover(event) }
  override func mouseExited(with event: NSEvent) {
    guard !isDragging else { return }
    hoverFraction = nil
    onHover?(nil)
  }

  private func hover(_ event: NSEvent) {
    guard !isDragging else { return }
    let f = fraction(atWindowPoint: event.locationInWindow)
    hoverFraction = f
    onHover?(f)
  }

  override func mouseDown(with event: NSEvent) {
    isDragging = true
    dragMoved = false
    dragStartX = event.locationInWindow.x
    var f = fraction(atWindowPoint: event.locationInWindow)
    hoverFraction = f
    // The knob sets off for the pressed spot at once (the jump itself happens on release), so
    // nothing lights up at the old spot.
    value = f
    layoutBar(duration: 0.12)
    onDrag?(f)
    while let e = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
      f = fraction(atWindowPoint: e.locationInWindow)
      if e.type == .leftMouseUp { break }
      // Dragging: once the knob has arrived under the pointer it follows it directly; until then
      // its glide just re-aims at the pointer.
      if !dragMoved, glideTarget == nil, abs(e.locationInWindow.x - dragStartX) > 4 { dragMoved = true }
      hoverFraction = f
      value = f
      onDrag?(f)
    }
    let moved = dragMoved
    isDragging = false
    dragMoved = false
    hoverFraction = f
    layoutBar(duration: 0.12)
    onCommit?(f)
    if !moved { pulse() }
    // The mouse may have been released outside the bar.
    if let w = window, !band.contains(convert(w.mouseLocationOutsideOfEventStream, from: nil)) {
      hoverFraction = nil
      onHover?(nil)
    }
  }

  /// A right click at a spot of the bar (the seek bar's scene menu). Not set: left to the view behind.
  var onRightClick: ((Double, NSPoint) -> Void)?
  override func rightMouseDown(with event: NSEvent) { if onRightClick == nil { super.rightMouseDown(with: event) } }
  override func rightMouseUp(with event: NSEvent) {
    guard let onRightClick else { return super.rightMouseUp(with: event) }
    onRightClick(fraction(atWindowPoint: event.locationInWindow), event.locationInWindow)
  }

  override func scrollWheel(with event: NSEvent) {
    // Left to the window (seek / volume by scrolling, as set in Settings).
    nextResponder?.scrollWheel(with: event)
  }
}
