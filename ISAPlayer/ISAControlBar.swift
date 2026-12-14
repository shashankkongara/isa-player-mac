//
//  ISAControlBar.swift
//  ISA Player
//
//  The on-screen playback controls: one bar over the bottom of the picture.
//
//      0:42:10  ━━━━━━━━━━━●────────────────────────────────  -1:31:05
//      ▶  ↺15  ↻15  🔊━━          Film title            ♪  CC  ▭  ⏲  ⚙  ⛶
//
//  Three big see-through buttons (back 15 s, play / pause, forward 15 s) sit in the middle of
//  the picture and fade in and out with the bar (ISACenterControls, at the end of this file).
//
//  Moving the mouse along the seek bar shows a large picture of that moment (ISAPreviews); a
//  click jumps there. Every size is worked out from the window's width, so the bar is compact in
//  a small window and large full screen on a big monitor, and follows the window between screens.
//
//  `defaults write <bundle id> isaModernControls -bool NO` brings back ISA Player's floating panel.
//

import Cocoa

// MARK: - Button

final class ISABarButton: NSControl {
  var symbols: [String] = [] {
    didSet { if symbols != oldValue { crossFade(); needsDisplay = true } }
  }
  /// Shown instead of the icon when set (e.g. "1.5×" on the speed button).
  var text: String? { didSet { if text != oldValue { crossFade(); needsDisplay = true } } }
  /// Icon height in points (set by the bar for the current scale).
  var iconSize: CGFloat = 20 { didSet { needsDisplay = true } }
  /// Highlighted (feature on, or its panel open).
  var isOn = false { didSet { if isOn != oldValue { animate() } } }
  private var hovering = false { didSet { animate() } }
  private var pressed = false { didSet { animate() } }

  // Eased 0...1 values, so hover, press and "on" fade instead of snapping.
  private var hoverAmount: CGFloat = 0
  private var pressAmount: CGFloat = 0
  private var onAmount: CGFloat = 0
  private var timer: Timer?
  private var lastTick: CFTimeInterval = 0

  init(symbols: [String], tag: Int = 0, toolTip: String) {
    super.init(frame: .zero)
    wantsLayer = true
    self.symbols = symbols
    self.tag = tag
    self.toolTip = toolTip
    setAccessibilityLabel(toolTip)
    setAccessibilityRole(.button)
  }

  required init?(coder: NSCoder) { fatalError() }

  private func crossFade() {
    guard window != nil, let layer else { return }
    let fade = CATransition()
    fade.type = .fade
    fade.duration = 0.16
    layer.add(fade, forKey: "isa.symbol")
  }

  private func animate() {
    guard timer == nil else { return }
    lastTick = CACurrentMediaTime()
    let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
      guard let self else { timer.invalidate(); return }
      if !self.step() { timer.invalidate(); self.timer = nil }
      self.needsDisplay = true
    }
    timer = t
    RunLoop.main.add(t, forMode: .common)
  }

  /// One animation step; false when everything has arrived.
  private func step() -> Bool {
    let now = CACurrentMediaTime()
    let dt = CGFloat(min(0.05, now - lastTick))
    lastTick = now
    var moving = false
    func ease(_ v: inout CGFloat, _ target: CGFloat, _ time: CGFloat) {
      v += (target - v) * (1 - exp(-dt / time))
      if abs(target - v) < 0.005 { v = target } else { moving = true }
    }
    ease(&hoverAmount, hovering ? 1 : 0, hovering ? 0.05 : 0.12)
    ease(&pressAmount, pressed ? 1 : 0, pressed ? 0.03 : 0.09)
    ease(&onAmount, isOn ? 1 : 0, 0.08)
    return moving
  }

  override func updateTrackingAreas() {
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                   owner: self, userInfo: nil))
  }

  override func mouseEntered(with event: NSEvent) { hovering = true }
  override func mouseExited(with event: NSEvent) { hovering = false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  /// Scroll wheel / trackpad over the button (the Fill screen button zooms). When set, scrolling
  /// here never reaches the window (no volume or seek change).
  var onScroll: ((NSEvent) -> Void)?

  override func scrollWheel(with event: NSEvent) {
    guard let onScroll else { super.scrollWheel(with: event); return }
    onScroll(event)
  }

  override func mouseDown(with event: NSEvent) {
    pressed = true
    // Follow the mouse until it is released; act only when released inside the button.
    while let e = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
      let inside = bounds.contains(convert(e.locationInWindow, from: nil))
      if e.type == .leftMouseUp {
        pressed = false
        if inside { sendAction(action, to: target) }
        break
      }
      pressed = inside
    }
  }

  override func draw(_ dirtyRect: NSRect) {
    // Soft round backdrop on hover / when on.
    let backdrop = max(hoverAmount * 0.14, onAmount * 0.2)
    if backdrop > 0.005 {
      let d = min(bounds.width, bounds.height) * (0.86 + 0.06 * hoverAmount - 0.06 * pressAmount)
      NSColor(white: 1, alpha: backdrop).setFill()
      NSBezierPath(ovalIn: NSRect(x: (bounds.width - d) / 2, y: (bounds.height - d) / 2, width: d, height: d)).fill()
    }
    let grow = 1 + 0.1 * hoverAmount - 0.14 * pressAmount
    let alpha = 0.86 + 0.14 * max(hoverAmount, onAmount) - 0.3 * pressAmount

    if let text {
      let font = NSFont.monospacedDigitSystemFont(ofSize: round(iconSize * 0.72 * grow), weight: .bold)
      let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor(white: 1, alpha: alpha)]
      let size = (text as NSString).size(withAttributes: attributes)
      (text as NSString).draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2),
                              withAttributes: attributes)
      return
    }
    let config = NSImage.SymbolConfiguration(pointSize: iconSize * grow, weight: .semibold)
    guard let image = NSImage.sf(symbols, withConfiguration: config) else { return }
    let s = image.size
    let rect = NSRect(x: (bounds.width - s.width) / 2, y: (bounds.height - s.height) / 2, width: s.width, height: s.height)
    // Tint the template symbol white.
    let tinted = NSImage(size: s, flipped: false) { r in
      image.draw(in: r)
      NSColor.white.set()
      r.fill(using: .sourceAtop)
      return true
    }
    tinted.draw(in: rect, from: .zero, operation: .sourceOver, fraction: alpha)
  }
}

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
  var marks: [Double] = [] { didSet { if marks != oldValue { rebuildMarks() } } }
  var trackHeight: CGFloat = 4 { didSet { if trackHeight != oldValue { layoutBar(duration: 0) } } }
  /// The track thickens and shows a knob under the mouse (seek bar); otherwise the knob is always
  /// shown and white (volume).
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

  static var animationsOn: Bool { UserDefaults.standard.object(forKey: "isaBarAnimations") as? Bool ?? true }

  private let track = CALayer()
  private let buffered = CALayer()
  private let hoverFill = CALayer()
  private let played = CAGradientLayer()
  private let marksLayer = CALayer()
  private let knob = CALayer()
  private let glow = CALayer()
  private let core = CALayer()
  private let ring = CAShapeLayer()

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
    for l in [track, buffered, hoverFill, played, marksLayer, ring, glow, knob] { layer?.addSublayer(l) }
    knob.addSublayer(core)
    played.startPoint = CGPoint(x: 0, y: 0.5)
    played.endPoint = CGPoint(x: 1, y: 0.5)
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
    track.backgroundColor = NSColor(white: 1, alpha: 0.28).cgColor
    buffered.backgroundColor = NSColor(white: 1, alpha: 0.30).cgColor
    hoverFill.backgroundColor = NSColor(white: 1, alpha: 0.25).cgColor
    if growsOnHover {
      played.colors = [ISAControlBar.accent.cgColor, ISAControlBar.accentHot.cgColor]
      knob.backgroundColor = ISAControlBar.accentHot.cgColor
    } else {
      played.colors = [ISAControlBar.accent.cgColor, ISAControlBar.accent.cgColor]
      knob.backgroundColor = NSColor.white.cgColor
    }
    glow.backgroundColor = ISAControlBar.accentHot.withAlphaComponent(0.3).cgColor
    glow.opacity = 0
    core.backgroundColor = NSColor(white: 1, alpha: 0.9).cgColor
    core.opacity = 0
    ring.strokeColor = ISAControlBar.accentHot.cgColor
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    let s = window?.backingScaleFactor ?? 2
    for l in [track, buffered, hoverFill, played, marksLayer, knob, glow, core, ring] { l.contentsScale = s }
  }

  override func layout() {
    super.layout()
    layoutBar(duration: 0)
    rebuildMarks()
  }

  // MARK: Geometry

  private var trackRect: NSRect {
    let h = trackHeight * (grown ? 1.75 : 1)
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

  private var knobDiameter: CGFloat { growsOnHover ? trackHeight * 1.75 * 2.3 : trackHeight * 3 }

  /// Set every layer to the current state. `duration` 0: at once; otherwise animated.
  private func layoutBar(duration: CFTimeInterval) {
    CATransaction.begin()
    CATransaction.setDisableActions(duration == 0 || !ISABarSlider.animationsOn)
    CATransaction.setAnimationDuration(duration)
    CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
    let t = trackRect
    let radius = t.height / 2
    for l in [track, buffered, hoverFill, played] { l.cornerRadius = radius }
    track.frame = t
    buffered.frame = fillRect(secondary)
    let hf = hoverFraction ?? 0
    hoverFill.frame = fillRect(max(hf, shown))
    hoverFill.opacity = growsOnHover && hoverFraction != nil && !isDragging && hf > shown ? 1 : 0
    played.frame = fillRect(shown)
    marksLayer.frame = t

    let d = knobDiameter
    knob.bounds = CGRect(x: 0, y: 0, width: d, height: d)
    knob.cornerRadius = d / 2
    knob.position = CGPoint(x: x(for: shown), y: bounds.midY)
    let pressed = isDragging && growsOnHover
    let knobScale: CGFloat = growsOnHover ? (grown ? (pressed ? 1.3 : 1) : 0.01) : 1
    knob.transform = CATransform3DMakeScale(knobScale, knobScale, 1)
    knob.opacity = growsOnHover && !grown ? 0 : 1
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
  }

  private func rebuildMarks() {
    marksLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
    let t = trackRect
    for m in marks where m > 0.002 && m < 0.998 {
      let tick = CALayer()
      tick.backgroundColor = NSColor(white: 0, alpha: 0.55).cgColor
      tick.frame = CGRect(x: t.width * CGFloat(m) - 1, y: 0, width: 2, height: t.height)
      tick.autoresizingMask = [.layerHeightSizable]
      marksLayer.addSublayer(tick)
    }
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
  func pulse() {
    guard ISABarSlider.animationsOn, growsOnHover else { return }
    let d = max(knobDiameter, trackHeight * 4)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    ring.path = CGPath(ellipseIn: CGRect(x: -d / 2, y: -d / 2, width: d, height: d), transform: nil)
    ring.position = CGPoint(x: x(for: value), y: bounds.midY)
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
    ring.add(group, forKey: "pulse")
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

  override func scrollWheel(with event: NSEvent) {
    // Left to the window (seek / volume by scrolling, as set in Settings).
    nextResponder?.scrollWheel(with: event)
  }
}

// MARK: - Preview above the seek bar

final class ISASeekPreviewView: NSView {
  private let imageLayer = CALayer()
  private let label = NSTextField(labelWithString: "")
  private let fetching = NSProgressIndicator()

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.masksToBounds = false
    imageLayer.backgroundColor = NSColor(white: 0.08, alpha: 0.92).cgColor
    imageLayer.contentsGravity = .resizeAspectFill
    imageLayer.masksToBounds = true
    imageLayer.borderColor = NSColor(white: 1, alpha: 0.9).cgColor
    imageLayer.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull(), "opacity": NSNull()]
    layer?.addSublayer(imageLayer)
    layer?.shadowColor = NSColor.black.cgColor
    layer?.shadowOpacity = 0.6
    layer?.shadowRadius = 12
    layer?.shadowOffset = CGSize(width: 0, height: -3)

    label.alignment = .center
    label.textColor = .white
    label.maximumNumberOfLines = 2
    label.lineBreakMode = .byTruncatingTail
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(white: 0, alpha: 0.9)
    shadow.shadowBlurRadius = 4
    label.shadow = shadow
    addSubview(label)

    fetching.style = .spinning
    fetching.controlSize = .small
    fetching.isDisplayedWhenStopped = false
    fetching.appearance = NSAppearance(named: .darkAqua)
    addSubview(fetching)
  }

  required init?(coder: NSCoder) { fatalError() }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// - Parameters:
  ///   - image: the picture, or nil when none is saved yet (only the time shows).
  ///   - pending: the exact picture is still being fetched.
  ///   - pictureSize: size of the picture area in points.
  func show(image: CGImage?, pending: Bool, text: String, pictureSize: NSSize, scale: CGFloat, hasPicture: Bool) {
    let labelHeight = ceil((text.contains("\n") ? 2.5 : 1.35) * 15 * scale)
    let gap = 6 * scale
    label.font = .monospacedDigitSystemFont(ofSize: 15 * scale, weight: .semibold)
    label.stringValue = text
    let pictureHeight = hasPicture ? pictureSize.height : 0
    setFrameSize(NSSize(width: pictureSize.width, height: pictureHeight + gap + labelHeight))
    label.frame = NSRect(x: 0, y: 0, width: pictureSize.width, height: labelHeight)
    imageLayer.isHidden = !hasPicture
    imageLayer.frame = NSRect(x: 0, y: labelHeight + gap, width: pictureSize.width, height: pictureHeight)
    imageLayer.cornerRadius = 7 * scale
    imageLayer.borderWidth = max(1.5, 2 * scale)
    imageLayer.contentsScale = window?.backingScaleFactor ?? 2
    imageLayer.contents = image
    imageLayer.opacity = image != nil && pending ? 0.82 : 1
    layer?.shadowOpacity = hasPicture ? 0.6 : 0
    if hasPicture && pending {
      fetching.frame = NSRect(x: pictureSize.width - 24, y: labelHeight + gap + pictureHeight - 24, width: 16, height: 16)
      fetching.startAnimation(nil)
    } else {
      fetching.stopAnimation(nil)
    }
  }
}

// MARK: - The bar

final class ISAControlBar: NSView {
  static var enabled: Bool = UserDefaults.standard.object(forKey: "isaModernControls") as? Bool ?? true
  /// Played part of the seek bar and its knob.
  static let accent = NSColor(srgbRed: 1.0, green: 0.42, blue: 0.21, alpha: 1)
  /// The warmer end of the played part of the seek bar, and its knob.
  static let accentHot = NSColor(srgbRed: 1.0, green: 0.27, blue: 0.36, alpha: 1)

  unowned let mainWindow: MainWindowController
  private var player: PlayerCore { mainWindow.player }

  let seekBar = ISABarSlider()
  private let elapsedLabel = NSTextField(labelWithString: "0:00")
  private let remainingLabel = NSTextField(labelWithString: "0:00")
  private let titleLabel = NSTextField(labelWithString: "")
  private let gradient = CAGradientLayer()
  let previewView = ISASeekPreviewView(frame: .zero)
  /// Back 15 s / play / forward 15 s in the middle of the picture (nil when switched off).
  let center: ISACenterControls? = ISACenterControls(frame: .zero)

  private let playButton = ISABarButton(symbols: ["play.fill"], toolTip: "Play / Pause (Space)")
  private let backButton = ISABarButton(symbols: ISACenterControls.skipSymbols(back: true), toolTip: "Back")
  private let forwardButton = ISABarButton(symbols: ISACenterControls.skipSymbols(back: false), toolTip: "Forward")
  private let muteButton = ISABarButton(symbols: ["speaker.wave.2.fill"], toolTip: "Mute (M)")
  private let volumeSlider = ISABarSlider()
  private let audioButton = ISABarButton(symbols: ["waveform.circle", "speaker.wave.2"],
                                         tag: Preference.ToolBarButton.audioTrack.rawValue, toolTip: "Audio track (A)")
  private let subButton = ISABarButton(symbols: ["captions.bubble"],
                                       tag: Preference.ToolBarButton.subTrack.rawValue, toolTip: "Subtitles (V)")
  private let barsButton = ISABarButton(symbols: ["rectangle.expand.vertical", "arrow.up.and.down.square"],
                                        tag: Preference.ToolBarButton.blackBars.rawValue, toolTip: "Fill screen (B)")
  private let speedButton = ISABarButton(symbols: ["gauge.with.dots.needle.67percent", "speedometer"], toolTip: "Playback speed")
  private let settingsButton = ISABarButton(symbols: ["slider.horizontal.3"],
                                            tag: Preference.ToolBarButton.settings.rawValue, toolTip: "Video, audio and subtitle settings")
  private let assistantButton = ISABarButton(symbols: ["sparkles"], toolTip: "Ask \(ISAAssistant.displayName)")
  private let fullScreenButton = ISABarButton(symbols: ["arrow.up.left.and.arrow.down.right"],
                                              tag: Preference.ToolBarButton.fullScreen.rawValue, toolTip: "Full screen (F)")

  private(set) var scale: CGFloat = 1
  private var hoverFraction: Double?
  private var pendingSeek: (fraction: Double, at: CFTimeInterval)?
  private var showRemaining = UserDefaults.standard.object(forKey: "isaShowRemainingTime") as? Bool ?? true

  /// Height for a window `width` points wide.
  static func scale(forWidth width: CGFloat) -> CGFloat { min(2.0, max(0.8, width / 1150)) }
  static func height(forWidth width: CGFloat) -> CGFloat { round(92 * scale(forWidth: width)) }

  init(mainWindow: MainWindowController) {
    self.mainWindow = mainWindow
    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    gradient.colors = [NSColor(white: 0, alpha: 0.78).cgColor, NSColor(white: 0, alpha: 0.45).cgColor, NSColor(white: 0, alpha: 0).cgColor]
    gradient.locations = [0, 0.5, 1]
    gradient.startPoint = CGPoint(x: 0.5, y: 0)
    gradient.endPoint = CGPoint(x: 0.5, y: 1)
    gradient.actions = ["bounds": NSNull(), "position": NSNull()]
    layer?.addSublayer(gradient)

    for label in [elapsedLabel, remainingLabel, titleLabel] {
      label.textColor = .white
      label.lineBreakMode = .byTruncatingMiddle
      addSubview(label)
    }
    elapsedLabel.alignment = .left
    remainingLabel.alignment = .right
    titleLabel.alignment = .center
    titleLabel.textColor = NSColor(white: 1, alpha: 0.92)
    remainingLabel.addGestureRecognizer(NSClickGestureRecognizer(target: self, action: #selector(toggleRemaining)))
    remainingLabel.toolTip = "Click to switch between time left and total length"

    addSubview(seekBar)
    seekBar.onHover = { [unowned self] f in hoverFraction = f; updatePreview() }
    seekBar.onDrag = { [unowned self] f in hoverFraction = f; updatePreview(); updateTimes() }
    seekBar.onCommit = { [unowned self] f in
      guard player.info.state.active, let duration = player.info.videoDuration?.second, duration > 0 else { return }
      seekBar.value = f
      pendingSeek = (f, CACurrentMediaTime())
      // Key frame seek: instant, also on a network drive. (Arrow keys still step exactly.)
      // Sent without waiting: on a network drive a seek can take a moment, and the bar (and the
      // whole window) must not stop moving meanwhile.
      let target = player.isaPreviews.landingTime(for: duration * f) ?? duration * f
      player.mpv.asyncCommand(.seek, args: [String(format: "%.3f", target), "absolute+keyframes"], checkError: false,
                              replyUserdata: 0)
      updatePreview()
    }

    volumeSlider.growsOnHover = false
    volumeSlider.onDrag = { [unowned self] f in player.setVolume(f * maxVolume) }
    volumeSlider.onCommit = { [unowned self] f in player.setVolume(f * maxVolume) }
    addSubview(volumeSlider)

    for b in [playButton, backButton, forwardButton, muteButton, audioButton, subButton, barsButton,
              speedButton, settingsButton, assistantButton, fullScreenButton] {
      b.target = self
      addSubview(b)
    }
    playButton.action = #selector(playPause)
    backButton.action = #selector(skipBack)
    forwardButton.action = #selector(skipForward)
    skipSettingsChanged()
    if let center {
      center.buttons.forEach { $0.target = self }
      center.backButton.action = #selector(skipBack)
      center.playButton.action = #selector(playPause)
      center.forwardButton.action = #selector(skipForward)
    }
    muteButton.action = #selector(mute)
    speedButton.action = #selector(showSpeedPanel)
    audioButton.action = #selector(showAudioPanel)
    subButton.action = #selector(showSubtitlePanel)
    settingsButton.action = #selector(showSettingsPanel)
    assistantButton.action = #selector(toggleAssistant)
    for b in [barsButton, fullScreenButton] {
      b.action = #selector(toolbar(_:))
    }
    // The wheel over the Fill screen button zooms in and out smoothly.
    barsButton.toolTip = "Fill screen (B) · scroll to zoom"
    barsButton.onScroll = { [weak self] event in
      guard let self else { return }
      self.mainWindow.showUI()
      // Away from you zooms in, whatever the scroll direction setting.
      var amount = Double(event.scrollingDeltaY)
      if event.isDirectionInvertedFromDevice { amount = -amount }
      if amount == 0 { return }
      self.player.isaZoomScroll(amount, precise: event.hasPreciseScrollingDeltas)
      self.refresh()
    }

    previewView.isHidden = true
    player.isaPreviews.onUpdate = { [weak self] in
      guard let self, self.hoverFraction != nil else { return }
      self.updatePreview()
    }
  }

  required init?(coder: NSCoder) { fatalError() }

  private var maxVolume: Double { max(100, Double(Preference.integer(for: .maxVolume))) }

  // The bar swallows clicks between its buttons, so they don't pause the film or drag the window.
  override func mouseDown(with event: NSEvent) {}
  override func mouseUp(with event: NSEvent) {}
  override func mouseDragged(with event: NSEvent) {}
  override func rightMouseDown(with event: NSEvent) {}
  override func rightMouseUp(with event: NSEvent) {}
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }

  // MARK: Actions

  @objc private func playPause() { player.info.state == .paused ? player.resume() : player.pause() }
  @objc private func skipBack() { player.seek(relativeSecond: -ISACenterControls.skipSeconds, option: .relative) }
  @objc private func skipForward() { player.seek(relativeSecond: ISACenterControls.skipSeconds, option: .relative) }
  @objc private func mute() { player.toggleMute() }

  /// Skip length / centre button settings changed (Settings panel).
  func skipSettingsChanged() {
    backButton.symbols = ISACenterControls.skipSymbols(back: true)
    forwardButton.symbols = ISACenterControls.skipSymbols(back: false)
    let skip = Int(ISACenterControls.skipSeconds)
    backButton.toolTip = "Back \(skip) seconds"
    forwardButton.toolTip = "Forward \(skip) seconds"
    center?.settingsChanged()
    refresh()
  }

  @objc private func toolbar(_ sender: ISABarButton) {
    // MainWindowController's own handler: it reads the tag and anchors menus to the view.
    let proxy = NSButton(frame: sender.bounds)
    proxy.tag = sender.tag
    proxy.isBordered = false
    proxy.title = ""
    proxy.isTransparent = true
    sender.addSubview(proxy)
    mainWindow.toolBarButtonAction(proxy)
    DispatchQueue.main.async { proxy.removeFromSuperview() }
  }

  @objc private func toggleRemaining() {
    showRemaining.toggle()
    UserDefaults.standard.set(showRemaining, forKey: "isaShowRemainingTime")
    updateTimes()
  }

  // MARK: Panels (audio, subtitles, speed)

  private(set) var panel: ISAMenuPanel?
  var isPanelOpen: Bool { panel.map { !$0.isClosing } ?? false }

  func closePanel(animated: Bool = true) { panel?.close(animated: animated) }

  private func open(_ title: String, _ sections: [ISAMenuPanel.Section], from button: ISABarButton,
                    rebuild: (() -> [ISAMenuPanel.Section])? = nil) {
    let wasSame = panel?.anchor === button && isPanelOpen
    closePanel(animated: !wasSame)
    guard !wasSame, let host = superview else { return }
    let p = ISAMenuPanel(title: title, sections: sections, scale: scale)
    p.rebuild = rebuild
    p.onClose = { [weak self, weak p] in
      guard let self, self.panel === p else { return }
      self.panel = nil
      button.isOn = false
      self.refresh()
    }
    panel = p
    button.isOn = true
    hidePreview()
    p.show(in: host, above: button, floor: convert(bounds, to: host).minY + seekBar.frame.maxY - seekBar.bleed)
  }

  /// A track's name for the panels: its language (or title), and the details under it.
  private func describe(_ track: MPVTrack) -> (String, String?) {
    var main = track.readableLanguage.flatMap { track.lang == "und" ? nil : $0 } ?? ""
    var details: [String] = []
    if let title = track.title, !title.isEmpty {
      if main.isEmpty { main = title } else if title.lowercased() != main.lowercased() { details.append(title) }
    }
    if main.isEmpty { main = "Track \(track.id)" }
    if let codec = track.codec {
      let names = ["subrip": "SRT", "hdmv_pgs_subtitle": "PGS", "dvd_subtitle": "DVD", "webvtt": "WebVTT",
                   "mov_text": "Text", "eac3": "Dolby Digital Plus", "ac3": "Dolby Digital", "truehd": "Dolby TrueHD",
                   "dts": "DTS", "aac": "AAC", "opus": "Opus", "flac": "FLAC", "mp3": "MP3", "pcm_s16le": "PCM",
                   "pcm_s24le": "PCM"]
      details.append(names[codec.lowercased()] ?? codec.uppercased())
    }
    if track.type == .audio, let ch = track.demuxChannelCount {
      details.append([1: "Mono", 2: "Stereo", 6: "5.1", 8: "7.1"][ch] ?? "\(ch) ch")
    }
    if track.isForced { details.append("Forced") }
    if track.isExternal { details.append("File") }
    return (main, details.isEmpty ? nil : details.joined(separator: " · "))
  }

  @objc private func showAudioPanel() {
    let tracks = player.info.audioTracks
    let items: [ISAMenuPanel.Item] = tracks.map { track in
      let (title, detail) = describe(track)
      return .init(title: title, detail: detail, checked: track.id == player.info.aid) { [weak self] in
        self?.player.setTrack(track.id, forType: .audio)
      }
    }
    let empty = [ISAMenuPanel.Item(title: "No audio tracks", action: {})]
    open("Audio", [.init(items: items.isEmpty ? empty : items)], from: audioButton)
  }

  @objc private func showSubtitlePanel() {
    let info = player.info
    var tracks: [ISAMenuPanel.Item] = [.init(title: "Off", checked: info.sid == 0) { [weak self] in
      self?.player.setTrack(0, forType: .sub)
    }]
    for track in info.subTracks {
      let (title, detail) = describe(track)
      tracks.append(.init(title: title, detail: detail, checked: track.id == info.sid) { [weak self] in
        self?.player.setTrack(track.id, forType: .sub)
      })
    }
    // Subtitle files in the film's folder that aren't loaded yet.
    let loaded = Set(info.subTracks.compactMap { $0.externalFilename })
    let files = info.currentSubsInfo.filter { !loaded.contains($0.path) }
      .sorted { $0.filename.localizedStandardCompare($1.filename) == .orderedAscending }
      .map { file in ISAMenuPanel.Item(title: "\(file.filename).\(file.ext)", symbol: "doc.text") { [weak self] in
        self?.player.loadExternalSubFile(file.url)
      } }
    let w = mainWindow
    let generating = player.isaAutoSubtitles.isRunning
    let more: [ISAMenuPanel.Item] = [
      .init(title: "English from SubtitleCat", symbol: "globe") { [weak self] in self?.player.isaSubtitleCat.search() },
      .init(title: generating ? "Stop generating subtitles" : "Generate English subtitles",
            detail: generating ? nil : "Made on this Mac from the audio", symbol: generating ? "stop.circle" : "waveform") { [weak self] in
        self?.player.isaAutoSubtitles.toggle()
      },
      .init(title: "Search online…", symbol: "magnifyingglass") { w.isaSearchSubtitlesOnline(NSMenuItem()) },
      .init(title: "Load a subtitle file…", symbol: "folder") { w.menuActionHandler.menuLoadExternalSub(NSMenuItem()) },
      .init(title: "Subtitle style…", symbol: "textformat.size") { w.isaShowSubtitleStyle(NSMenuItem()) },
    ]
    open("Subtitles", [.init(items: tracks), .init(title: "In this folder", items: files), .init(title: "More", items: more)],
         from: subButton)
  }

  @objc private func showSpeedPanel() {
    let current = player.mpv.getDouble(MPVOption.PlaybackControl.speed)
    let items: [ISAMenuPanel.Item] = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0].map { speed in
      .init(title: speed == 1 ? "Normal" : ISAControlBar.speedText(speed),
            checked: abs(current - speed) < 0.01) { [weak self] in self?.player.setSpeed(speed) }
    }
    open("Playback speed", [.init(items: items)], from: speedButton)
  }

  @objc private func showSettingsPanel() {
    open("Settings", settingsSections(), from: settingsButton) { [weak self] in self?.settingsSections() ?? [] }
  }

  private func settingsSections() -> [ISAMenuPanel.Section] {
    let p = player, w = mainWindow
    func seconds(_ v: Double) -> String { abs(v) < 0.05 ? "0 s" : String(format: "%+.1f s", v) }
    let subScale = p.isaUserSubScale
    let subDelay = p.mpv.getDouble(MPVOption.Subtitles.subDelay)
    let audioDelay = p.mpv.getDouble(MPVOption.Audio.audioDelay)
    let auto = Preference.bool(for: .isaAutoRemoveBlackBars)
    var picture: [ISAMenuPanel.Item] = [
      .init(title: "Fill screen", detail: "B", checked: p.isBlackBarRemovalOn, symbol: "rectangle.expand.vertical",
            staysOpen: true) { p.toggleBlackBars() },
      .init(title: "Fill screen automatically", checked: auto, symbol: "wand.and.stars", staysOpen: true) {
        Preference.set(!auto, for: .isaAutoRemoveBlackBars)
        if !auto, !p.isBlackBarRemovalOn, p.info.state.active { p.setBlackBarRemoval(true) }
      },
      .init(title: "Zoom", symbol: "plus.magnifyingglass",
            value: ISAControlBar.zoomText(p.isaZoomGoal, fill: p.isaFillZoom),
            slider: .init(value: p.isaZoomGoal, range: 1...PlayerCore.isaMaxZoom,
                          text: { ISAControlBar.zoomText($0, fill: p.isaFillZoom) },
                          changed: { p.isaSetZoom($0) })),
      .init(title: "Zoom in key", detail: "Click, then press a key", symbol: "keyboard",
            value: ISAZoomKeys.display(ISAZoomKeys.zoomIn), recordKey: { key in
              if key == ISAZoomKeys.zoomOut { ISAZoomKeys.zoomOut = ISAZoomKeys.zoomIn }
              ISAZoomKeys.zoomIn = key
            }),
      .init(title: "Zoom out key", detail: "Click, then press a key", symbol: "keyboard",
            value: ISAZoomKeys.display(ISAZoomKeys.zoomOut), recordKey: { key in
              if key == ISAZoomKeys.zoomIn { ISAZoomKeys.zoomIn = ISAZoomKeys.zoomOut }
              ISAZoomKeys.zoomOut = key
            }),
    ]
    let subtitles: [ISAMenuPanel.Item] = [
      .init(title: "Size", symbol: "textformat.size", value: "\(Int((subScale * 100).rounded()))%",
            stepper: ({ p.setSubScale(max(0.3, subScale - 0.1)) }, { p.setSubScale(min(3, subScale + 0.1)) })),
      .init(title: "Timing", detail: "− shows them earlier", symbol: "clock", value: seconds(subDelay),
            stepper: ({ p.setSubDelay(subDelay - 0.1) }, { p.setSubDelay(subDelay + 0.1) })),
    ]
    let audio: [ISAMenuPanel.Item] = [
      .init(title: "Timing", detail: "− plays the sound earlier", symbol: "clock", value: seconds(audioDelay),
            stepper: ({ p.setAudioDelay(audioDelay - 0.1) }, { p.setAudioDelay(audioDelay + 0.1) })),
    ]
    if ISAZoomKeys.zoomIn != ISAZoomKeys.defaultIn || ISAZoomKeys.zoomOut != ISAZoomKeys.defaultOut {
      picture.append(.init(title: "Zoom keys back to + and −", symbol: "arrow.counterclockwise", staysOpen: true) {
        ISAZoomKeys.zoomIn = ISAZoomKeys.defaultIn; ISAZoomKeys.zoomOut = ISAZoomKeys.defaultOut
      })
    }
    var resets: [ISAMenuPanel.Item] = []
    if abs(subDelay) > 0.01 || abs(audioDelay) > 0.01 || abs(subScale - 1) > 0.01 {
      resets.append(.init(title: "Reset size and timing", symbol: "arrow.counterclockwise", staysOpen: true) {
        p.setSubScale(1); p.setSubDelay(0); p.setAudioDelay(0)
      })
    }
    let window: [ISAMenuPanel.Item] = [
      .init(title: "Keep window on top", checked: w.isOntop, symbol: "pin", staysOpen: true) {
        w.setWindowFloatingOnTop(!w.isOntop)
      },
      .init(title: "Picture in picture", symbol: "pip.enter") { w.enterPIP() },
      .init(title: "Take a screenshot", symbol: "camera") { _ = p.screenshot() },
      .init(title: "All settings…", symbol: "slider.horizontal.3") { w.sidebars.show(sidebar: .settings) },
    ]
    let C = ISACenterControls.self
    let skipIndex = C.skipChoices.firstIndex(of: C.skipSeconds) ?? 2
    let sizeIndex = C.sizeChoices.firstIndex { $0.value == C.sizeFactor } ?? 1
    let backdrop = C.backdrop
    func changed() { for b in PlayerCore.playerCores.compactMap({ $0.mainWindow?.isaControlBar }) { b.skipSettingsChanged() } }
    var centre: [ISAMenuPanel.Item] = [
      .init(title: "Show centre buttons", detail: "Back, play / pause, forward", checked: C.enabled,
            symbol: "play.circle", staysOpen: true) { C.enabled.toggle(); changed() },
      .init(title: "Skip", detail: "Also the bar's skip buttons", symbol: "goforward", value: "\(Int(C.skipSeconds)) s",
            stepper: ({ C.skipSeconds = C.skipChoices[max(0, skipIndex - 1)]; changed() },
                      { C.skipSeconds = C.skipChoices[min(C.skipChoices.count - 1, skipIndex + 1)]; changed() })),
    ]
    if C.enabled {
      centre += [
        .init(title: "Size", symbol: "circle.circle", value: C.sizeChoices[sizeIndex].name,
              stepper: ({ C.sizeFactor = C.sizeChoices[max(0, sizeIndex - 1)].value; changed() },
                        { C.sizeFactor = C.sizeChoices[min(C.sizeChoices.count - 1, sizeIndex + 1)].value; changed() })),
        .init(title: "Background", detail: "0% shows only the icons", symbol: "circle.lefthalf.filled",
              value: "\(Int((backdrop * 100).rounded()))%",
              stepper: ({ C.backdrop = max(0, backdrop - 0.05); changed() }, { C.backdrop = min(0.6, backdrop + 0.05); changed() })),
      ]
    }
    return [.init(title: "Picture", items: picture), .init(title: "Centre buttons", items: centre),
            .init(title: "Subtitles", items: subtitles),
            .init(title: "Audio", items: audio + resets), .init(title: "More", items: window)]
  }

  /// "Normal", "Fill screen" or a percentage of the normal picture.
  static func zoomText(_ z: Double, fill: Double) -> String {
    if fill > 1.0001, abs(log(z) - log(fill)) < 0.012 { return "Fill screen" }
    if z <= 1.0005 { return "Normal" }
    return "\(Int((z * 100).rounded()))%"
  }

  static func speedText(_ speed: Double) -> String {
    (String(format: "%.2f", speed).replacingOccurrences(of: #"\.?0+$"#, with: "", options: .regularExpression)) + "×"
  }

  // MARK: State

  /// Bring every control up to date with the player. Cheap; called from the UI sync timer.
  func refresh() {
    let info = player.info
    let duration = info.videoDuration?.second ?? 0
    let position = info.videoPosition?.second ?? 0
    if let pending = pendingSeek, duration > 0,
       abs(position / duration - pending.fraction) * duration < 8 || CACurrentMediaTime() - pending.at > 4 {
      pendingSeek = nil
    }
    if !seekBar.isDragging, pendingSeek == nil {
      // Until the player reaches a spot that was just clicked, the knob stays there instead of
      // jumping back to the old position for a moment.
      seekBar.value = duration > 0 ? min(1, max(0, position / duration)) : 0
    }
    seekBar.secondary = duration > 0 && info.cacheTime > 0 ? min(1, Double(info.cacheTime) / duration) : 0
    updateTimes()

    let paused = info.state == .paused || !info.state.active
    playButton.symbols = [paused ? "play.fill" : "pause.fill"]
    center?.update(paused: paused, active: info.state.active)
    let muted = info.isMuted || info.volume == 0
    muteButton.symbols = muted ? ["speaker.slash.fill"] : (info.volume < 34 ? ["speaker.wave.1.fill"] : ["speaker.wave.2.fill"])
    if !volumeSlider.isDragging { volumeSlider.value = min(1, info.volume / maxVolume) }
    let hasAudio = info.aid != 0
    muteButton.isEnabled = hasAudio
    if isPanelOpen, panel?.anchor === settingsButton { panel?.setSliderValue(player.isaZoomGoal) }
    barsButton.isOn = info.isaBlackBars.enabled || info.isaBlackBars.fill.customZoom != nil
    barsButton.symbols = info.isaBlackBars.enabled ? ["rectangle.inset.filled", "arrow.up.and.down.square.fill"]
                                                   : ["rectangle.expand.vertical", "arrow.up.and.down.square"]
    // The user's own zoom shows as a number on the button (e.g. 1.5×).
    barsButton.text = info.isaBlackBars.fill.customZoom.map { String(format: "%.1f×", $0) }
    subButton.symbols = [info.sid != 0 ? "captions.bubble.fill" : "captions.bubble"]
    let speed = info.playSpeed
    speedButton.text = abs(speed - 1) < 0.001 ? nil : ISAControlBar.speedText(speed)
    fullScreenButton.symbols = mainWindow.fsState.isFullscreen ? ["arrow.down.right.and.arrow.up.left"]
                                                               : ["arrow.up.left.and.arrow.down.right"]
    if seekBar.marks.count != info.chapters.count { chaptersChanged() }
    let shown: String
    if !info.isNetworkResource, let url = info.currentURL {
      shown = url.deletingPathExtension().lastPathComponent
    } else {
      shown = player.getMediaTitle()
    }
    if titleLabel.stringValue != shown { titleLabel.stringValue = shown }
  }

  func chaptersChanged() {
    guard let duration = player.info.videoDuration?.second, duration > 0 else { seekBar.marks = []; return }
    seekBar.marks = player.info.chapters.map { $0.time.second / duration }
  }

  private func updateTimes() {
    let info = player.info
    guard let duration = info.videoDuration else { return }
    var position = info.videoPosition ?? .zero
    if seekBar.isDragging, let f = hoverFraction { position = VideoTime(duration.second * f) }
    else if let pending = pendingSeek { position = VideoTime(duration.second * pending.fraction) }
    elapsedLabel.stringValue = position.stringRepresentation
    let left = VideoTime(max(0, duration.second - position.second))
    remainingLabel.stringValue = showRemaining ? "-" + left.stringRepresentation : duration.stringRepresentation
  }

  // MARK: Layout

  override func layout() {
    super.layout()
    let s = ISAControlBar.scale(forWidth: bounds.width)
    scale = s
    gradient.frame = NSRect(x: 0, y: 0, width: bounds.width, height: bounds.height * 1.9)

    let margin = round(22 * s)
    let bottomPad = round(10 * s)
    let box = round(42 * s)            // button hit box
    let gap = round(4 * s)
    let seekRow = round(24 * s)
    let seekY = bottomPad + box + round(2 * s)

    // Seek row.
    let timeFont = NSFont.monospacedDigitSystemFont(ofSize: round(13 * s), weight: .medium)
    elapsedLabel.font = timeFont
    remainingLabel.font = timeFont
    let hours = (player.info.videoDuration?.second ?? 0) >= 3600
    let timeWidth = ceil((("-" + (hours ? "0:00:00" : "00:00")) as NSString).size(withAttributes: [.font: timeFont]).width) + 4
    let labelHeight = ceil(timeFont.ascender - timeFont.descender) + 2
    let labelY = seekY + (seekRow - labelHeight) / 2
    elapsedLabel.frame = NSRect(x: margin, y: labelY, width: timeWidth, height: labelHeight)
    remainingLabel.frame = NSRect(x: bounds.width - margin - timeWidth, y: labelY, width: timeWidth, height: labelHeight)
    let barX = margin + timeWidth + round(10 * s)
    seekBar.bleed = min(barX - 2, seekY - 1, round(14 * s))
    seekBar.frame = NSRect(x: barX, y: seekY, width: max(40, bounds.width - 2 * barX), height: seekRow)
      .insetBy(dx: -seekBar.bleed, dy: -seekBar.bleed)
    seekBar.trackHeight = max(3, round(4 * s))

    // Buttons. Fewer of them when the window is narrow.
    let narrow = bounds.width < 620, tiny = bounds.width < 470
    speedButton.isHidden = narrow
    settingsButton.isHidden = narrow
    assistantButton.isHidden = tiny
    backButton.isHidden = tiny
    volumeSlider.isHidden = narrow

    var x = margin - round(8 * s)
    func placeLeft(_ view: NSView, width: CGFloat) {
      guard !view.isHidden else { return }
      view.frame = NSRect(x: x, y: bottomPad, width: width, height: box)
      x += width + gap
    }
    playButton.iconSize = 25 * s
    for b in [backButton, forwardButton, muteButton] { b.iconSize = 20 * s }
    placeLeft(playButton, width: box)
    placeLeft(backButton, width: box)
    placeLeft(forwardButton, width: box)
    placeLeft(muteButton, width: box)
    volumeSlider.trackHeight = max(3, round(3.5 * s))
    placeLeft(volumeSlider, width: round(76 * s))
    let leftEnd = x

    var rx = bounds.width - margin + round(8 * s)
    for b in [fullScreenButton, settingsButton, speedButton, barsButton, subButton, audioButton, assistantButton] where !b.isHidden {
      b.iconSize = 20 * s
      rx -= box
      b.frame = NSRect(x: rx, y: bottomPad, width: box, height: box)
      rx -= gap
    }
    let rightStart = rx

    // Title, centred in the window when it fits between the two groups.
    let titleFont = NSFont.systemFont(ofSize: round(14.5 * s), weight: .medium)
    titleLabel.font = titleFont
    let titleHeight = ceil(titleFont.ascender - titleFont.descender) + 2
    let free = rightStart - leftEnd - round(24 * s)
    titleLabel.isHidden = free < 90
    let half = min(bounds.width / 2 - leftEnd, rightStart - bounds.width / 2) - round(12 * s)
    let titleWidth = max(0, half * 2)
    titleLabel.frame = NSRect(x: bounds.width / 2 - titleWidth / 2, y: bottomPad + (box - titleHeight) / 2,
                              width: titleWidth, height: titleHeight)
    if hoverFraction != nil { updatePreview() }
    if let p = assistantPanel, let host = superview {
      p.place()
      center?.rightInset = host.bounds.width - p.frame.minX
    }
  }

  // MARK: Assistant (Isa)

  private(set) var assistantPanel: ISAAssistantPanel?
  var isAssistantOpen: Bool { assistantPanel != nil }

  @objc func toggleAssistant() {
    if assistantPanel != nil { closeAssistant() } else { openAssistant() }
  }

  func openAssistant() {
    guard assistantPanel == nil, let host = superview else { return }
    closePanel(animated: false)
    hidePreview()
    let p = ISAAssistantPanel(bar: self)
    assistantPanel = p
    assistantButton.isOn = true
    p.show(in: host)
    center?.rightInset = host.bounds.width - p.frame.minX
    // Keep the bar up (and the pointer) while the panel is open.
    isHidden = false
    if alphaValue < 1 { animator().alphaValue = 1 }
    mainWindow.fadeableViews.update()
  }

  /// The sparkle button's centre in `view`'s coordinates (where Isa's panel opens from).
  func assistantButtonCenter(in view: NSView) -> NSPoint? {
    guard !assistantButton.isHidden, assistantButton.window != nil else { return nil }
    return view.convert(NSPoint(x: assistantButton.bounds.midX, y: assistantButton.bounds.midY), from: assistantButton)
  }

  func closeAssistant() {
    assistantPanel?.close()
    assistantPanel = nil
    assistantButton.isOn = false
    center?.rightInset = 0
    // Normal auto-hide again, starting from now.
    mainWindow.fadeableViews.update()
    if mainWindow.animationState == .shown || mainWindow.animationState == .willShow { mainWindow.updateTimer() }
    else { mainWindow.hideUI() }   // everything else already faded: let the bar follow
  }

  /// `script-message isa-assistant open|close|toggle|settings|chat|ask <text>|chip <n>|clear|stop|
  /// dump <file>|frame <file>|context <file>|title <text>|selftest <file>`
  func handleAssistantMessage(_ args: [String]) {
    let player = mainWindow.player
    switch args.first ?? "" {
    case "open": mainWindow.showUI(); openAssistant()
    case "close": closeAssistant()
    case "toggle": mainWindow.showUI(); toggleAssistant()
    case "settings": openAssistant(); assistantPanel?.showSettings(true)
    case "chat": openAssistant(); assistantPanel?.showSettings(false)
    case "ask" where args.count > 1:
      openAssistant()
      assistantPanel?.showSettings(false)
      player.isaAssistant.ask(args.dropFirst().joined(separator: " "), attachFrame: false)
    case "askframe" where args.count > 1:
      openAssistant()
      assistantPanel?.showSettings(false)
      player.isaAssistant.ask(args.dropFirst().joined(separator: " "), attachFrame: true)
    case "chip" where args.count > 1:
      if let i = Int(args[1]), ISAAssistant.chips.indices.contains(i) {
        openAssistant()
        assistantPanel?.showSettings(false)
        player.isaAssistant.ask(ISAAssistant.chips[i], attachFrame: i <= 1)
      }
    case "clear": player.isaAssistant.clear()
    case "uistate" where args.count > 1:
      // Test: is the bar up while Isa is open, and does it fade again after?
      let c = center
      let text = "panel=\(isAssistantOpen) sparkleOn=\(assistantButton.isOn) bar.hidden=\(isHidden) bar.alpha=\(alphaValue) "
        + "center.hidden=\(c?.isHidden ?? true) center.alpha=\(c?.alphaValue ?? 0) state=\(mainWindow.animationState) fs=\(mainWindow.fsState.isFullscreen)\n"
      try? text.write(toFile: args[1], atomically: true, encoding: .utf8)
    case "titles" where args.count > 1:
      // Test: every visible title must name the file now playing.
      let text = "window=\(mainWindow.window?.title ?? "")\nbar=\(titleLabel.stringValue)\n"
        + "isa=\(assistantPanel?.watchingTitle ?? "")\nfile=\(player.info.currentURL?.lastPathComponent ?? "")\n"
      try? text.write(toFile: args[1], atomically: true, encoding: .utf8)
    case "openwith" where args.count > 1:
      // Test: the path Finder's "Open With" takes (AppDelegate → PlayerCore.openURLs).
      _ = PlayerCore.openURLs([URL(fileURLWithPath: args.dropFirst().joined(separator: " "))])
    case "closewindow": mainWindow.window?.close()   // test: the panel must not come back
    case "stop": player.isaAssistant.stop()
    case "type" where args.count > 1: assistantPanel?.input.stringValue = args.dropFirst().joined(separator: " ")
    case "dump" where args.count > 1:
      player.isaAssistant.dump(to: args[1], panelOpen: isAssistantOpen)
      if let text = assistantPanel?.renderedChatText { try? text.write(toFile: args[1] + ".chat.txt", atomically: true, encoding: .utf8) }
    case "frame" where args.count > 1: player.isaAssistant.saveFrame(to: args[1])
    case "context" where args.count > 1: player.isaAssistant.saveContext(to: args[1])
    case "title" where args.count > 1: player.isaAssistant.setTitle(args.dropFirst().joined(separator: " "))
    case "selftest" where args.count > 1: ISAAssistantSelfTest.run(to: args[1])
    case "orb":
      // Pin the orb's state for screenshots: orb idle|listening|thinking|answering|error|auto [level].
      let states: [String: ISAAssistantOrb.State] = ["idle": .idle, "listening": .listening, "thinking": .thinking,
                                                     "answering": .answering, "error": .error]
      assistantPanel?.forcedOrbState = args.count > 1 ? states[args[1]] : nil
      if args.count > 2, let level = Float(args[2]) {
        assistantPanel?.bigOrb.setLevel(level); assistantPanel?.headerOrb.setLevel(level)
      }
    case "listen": openAssistant(); assistantPanel?.startListening(hold: args.count > 1 && args[1] == "hold")
    case "listenstop": assistantPanel?.finishListening(send: args.count > 1 && args[1] == "send")
    case "sources" where args.count > 1:
      if let i = Int(args[1]), player.isaAssistant.messages.indices.contains(i) {
        assistantPanel?.toggleSources(player.isaAssistant.messages[i])
      }
    case "deeper" where args.count > 1:
      if let i = Int(args[1]), player.isaAssistant.messages.indices.contains(i) {
        player.isaAssistant.askDeeper(player.isaAssistant.messages[i])
      }
    case "speak" where args.count > 1:
      // Voice-output check: read a sentence with the chosen voice.
      let sp = assistantPanel?.speaker ?? ISAAssistantSpeaker()
      sp.feed(args.dropFirst().joined(separator: " ")); sp.finish()
    case "transcribe" where args.count > 2: ISAVoiceSelfTest.transcribe(args[1], to: args[2])
    case "typetest" where args.count > 2:
      // Types text with real key events through AppKit's own order (window key equivalents, the
      // menus, then the first responder), as if pressed on the keyboard: typetest <field> <out> <text…>
      // field = input | key (the settings API key field) | video (keys to the picture).
      ISAKeyTest.run(bar: self, field: args[1], out: args[2], text: args.dropFirst(3).joined(separator: " "))
    case "voiceerror" where args.count > 1:
      let errors: [String: ISAVoiceError] = ["mic": .micDenied, "speech": .speechDenied, "noaudio": .noAudio, "nothing": .nothingHeard]
      if let e = errors[args[1]] { openAssistant(); assistantPanel?.showVoiceErrorForTest(e) }
    case "voicefile" where args.count > 1:
      // The panel's own voice flow (mic button), with a recording in place of the microphone.
      ISAAssistantListener.testFile = args[1]
      ISAAssistantListener.debugResults = true
      openAssistant(); assistantPanel?.startListening()
    case "mictest" where args.count > 2:
      // Listens through the real microphone for <seconds>, writes level/buffers/transcript length.
      ISAKeyTest.micTest(seconds: Double(args[1]) ?? 6, out: args[2])
    case "openprobe" where args.count > 1:
      // Opens the panel and samples how it looks every 50 ms for 1 s (opacity, mask, orb scale, bar).
      mainWindow.showUI()
      if assistantPanel != nil { closeAssistant() }
      let t0 = CACurrentMediaTime()
      openAssistant()
      var lines: [String] = []
      for i in 0...20 {
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.05) { [weak self] in
          let state = self?.assistantPanel?.settledState ?? "no panel"
          lines.append(String(format: "%4.0fms %@", (CACurrentMediaTime() - t0) * 1000, state))
          if i == 20 { try? (lines.joined(separator: "\n") + "\n").write(toFile: args[1], atomically: true, encoding: .utf8) }
        }
      }
    case "orbstats" where args.count > 1:
      let orbs = [assistantPanel?.bigOrb, assistantPanel?.headerOrb].compactMap { $0 }
      let text = orbs.map { String(format: "visible=%d frames=%d gpu=%.3fms ", $0.isHiddenOrHasHiddenAncestor ? 0 : 1, $0.framesDrawn, $0.gpuMilliseconds) + $0.debugGeometry }
      try? (text.joined(separator: "\n") + "\n").write(toFile: args[1], atomically: true, encoding: .utf8)
    case "history":
      // history [search text…]: opens Isa's history page (and types a search).
      openAssistant(); assistantPanel?.showHistory(true)
      if args.count > 1, let h = assistantPanel?.historyView {
        h.searchField.stringValue = args.dropFirst().joined(separator: " "); h.reloadList()
      }
    case "historyopen" where args.count > 1:
      if let h = assistantPanel?.historyView, let i = Int(args[1]) {
        let list = ISAAssistantHistory.shared.search(h.searchField.stringValue)
        if list.indices.contains(i) { h.open(list[i]) }
      }
    case "historyback": assistantPanel?.historyView.closeChat()
    case "settingsvoice": assistantPanel?.settings.scrollToVoice()
    case "header" where args.count > 1:
      try? ((assistantPanel?.headerState ?? "") + "\n").write(toFile: args[1], atomically: true, encoding: .utf8)
    case "click" where args.count > 1: assistantPanel?.clickHeader(args[1])
    case "wheel" where args.count > 1: if let d = Double(args[1]) { assistantPanel?.wheel(CGFloat(d)) }
    case "scrollstate" where args.count > 1:
      if let st = assistantPanel?.chatScrollState {
        try? "\(st.offset) \(st.max) \(st.following)\n".write(toFile: args[1], atomically: true, encoding: .utf8)
      }
    case "historydump" where args.count > 1:
      // Rows shown, the empty line, the open chat's text and whether it can be continued.
      ISAAssistantHistory.shared.flush()
      let h = assistantPanel?.historyView
      var lines = ["saved=\(ISAAssistantHistory.shared.chats.count)", "empty=\(h?.emptyText ?? "")",
                   "open=\(h?.openChat?.title ?? "")", "canContinue=\(h?.canContinue ?? false)"]
      lines += (h?.visibleRowTitles ?? []).map { "row=" + $0 }
      lines.append("detail=" + (h?.detailText ?? "").replacingOccurrences(of: "\n", with: " / "))
      lines.append("frames=" + (h?.debugFrames ?? ""))
      try? (lines.joined(separator: "\n") + "\n").write(toFile: args[1], atomically: true, encoding: .utf8)
    case "historydelete" where args.count > 1:
      if let i = Int(args[1]), ISAAssistantHistory.shared.chats.indices.contains(i) {
        ISAAssistantHistory.shared.delete(ISAAssistantHistory.shared.chats[i].id)
      }
    case "historyclear": ISAAssistantHistory.shared.clearAll()
    case "continue":
      if let c = assistantPanel?.historyView.openChat { player.isaAssistant.continueChat(c); assistantPanel?.showHistory(false) }
    case "previewvoice" where args.count > 2:
      if let e = ISAVoiceEngine(rawValue: args[1]) { openAssistant(); assistantPanel?.speaker.preview(engine: e, voice: args[2]) }
    case "speakstats" where args.count > 1:
      let sp = assistantPanel?.speaker
      let delays = (sp?.firstAudioDelays ?? []).map { String(format: "%.0f", $0 * 1000) }.joined(separator: ",")
      let text = "speaking=\(sp?.isSpeaking ?? false) engine=\(sp?.lastEngineUsed?.rawValue ?? "-") firstAudioMs=\(delays) error=\(sp?.lastError ?? "-") volume=\(player.mpv.getDouble(MPVOption.Audio.volume))\n"
      try? text.write(toFile: args[1], atomically: true, encoding: .utf8)
    case "speakstop": assistantPanel?.speaker.stop()
    case "voices" where args.count > 1:
      let text = ISAVoiceEngine.macVoices.prefix(10).map { "\($0.name) \($0.language) \(ISAVoiceEngine.qualityName($0.quality))" }.joined(separator: "\n")
      try? (text + "\n").write(toFile: args[1], atomically: true, encoding: .utf8)
    case "models":
      // Test hook: press "Refresh list"; "models <file>" writes the status line and the cached list.
      openAssistant(); assistantPanel?.showSettings(true)
      if args.count > 1, let settings = assistantPanel?.settings {
        let p = ISAAssistantSettings.provider
        let text = settings.modelStatusText + "\n" + ISAAssistantSettings.cachedModels(for: p).joined(separator: "\n")
        try? text.write(toFile: args[1], atomically: true, encoding: .utf8)
      } else {
        assistantPanel?.settings.refreshModels()
      }
    default: break
    }
  }

  // MARK: Preview

  /// For testing over mpv's IPC (a script can't move the mouse):
  /// `script-message isa-ui show` shows the controls, `isa-ui hover 0.4` also points at 40 %.
  func handleMessage(_ args: [String]) {
    if args.first == "winid", args.count > 1 {
      // The window's number, for `screencapture -l` (works for a window on another Space too).
      try? "\(mainWindow.window?.windowNumber ?? 0)".write(toFile: args[1], atomically: true, encoding: .utf8)
      return
    }
    if args.first == "winsize", args.count > 2, let w = Double(args[1]), let h = Double(args[2]), let win = mainWindow.window {
      // Tests: resize the window (points), keeping its top-left corner.
      var f = win.frame
      f.origin.y += f.height - h
      f.size = NSSize(width: w, height: h)
      win.setFrame(f, display: true)
      return
    }
    if args.first == "uitext", args.count > 1 {
      // Tests: write every text a user can read in the menus, both Settings windows, About and
      // the welcome window to a file (one "where<TAB>text" line each).
      ISAUIText.dump(to: args[1])
      return
    }
    if args.first == "toexternal", let win = mainWindow.window,
       let screen = NSScreen.screens.first(where: { $0.frame.origin != .zero }) {
      // Tests: move the window onto the external display (top-left), like tobuiltin.
      let v = screen.visibleFrame
      win.setFrameTopLeftPoint(NSPoint(x: v.minX + 40, y: v.maxY - 40))
      return
    }
    if args.first == "tobuiltin", let win = mainWindow.window,
       let screen = NSScreen.screens.first(where: { $0.frame.origin == .zero }) {
      // Tests: move the window onto the built-in (main) screen, top-left, so it is on screen even
      // when another display shows a full-screen space.
      let v = screen.visibleFrame
      win.setFrameTopLeftPoint(NSPoint(x: v.minX + 20, y: v.maxY - 20))
      return
    }
    if args.first == "layerinfo", args.count > 1 {
      // Tests: the video layer's transform and hand-over state.
      let l = mainWindow.videoView.videoLayer, t = l.transform
      try? "scale \(t.m11) \(t.m22) move \(t.m41) \(t.m42) pending \(l.isaHandoverPending) timer \(player.info.isaBlackBars.fill.timer != nil) zoom \(player.info.isaBlackBars.fill.mpvGeometry.zoom)"
        .write(toFile: args[1], atomically: true, encoding: .utf8)
      return
    }
    if args.first == "bars" { player.toggleBlackBars(); return }
    if args.first == "zoominfo", args.count > 1 {
      // Tests: the zoom now, where it is going, the fill size, the button and mpv's own values.
      let f = player.info.isaBlackBars.fill
      let line = String(format: "now %.4f goal %.4f fill %.4f custom %@ filled %@ moving %@ button %@ vzoom %.4f subscale %.4f subpos %.3f",
                        player.isaZoomNow, player.isaZoomGoal, player.isaFillZoom, f.customZoom.map { String($0) } ?? "nil",
                        String(player.info.isaBlackBars.enabled), String(f.timer != nil), barsButton.text ?? "-",
                        player.mpv.getDouble(MPVOption.Video.videoZoom), player.mpv.getDouble(MPVOption.Subtitles.subScale),
                        player.mpv.getDouble(MPVOption.Subtitles.subPos))
      try? line.write(toFile: args[1], atomically: true, encoding: .utf8)
      return
    }
    if args.first == "zoomscroll", args.count > 2, let lines = Int32(args[1]) {
      // Tests: a real scroll event (wheel lines, or trackpad pixels with "precise") over the Fill
      // screen button, through the button's own scrollWheel.
      let precise = args[2] == "precise"
      guard let cg = CGEvent(scrollWheelEvent2Source: nil, units: precise ? .pixel : .line, wheelCount: 1,
                             wheel1: lines, wheel2: 0, wheel3: 0), let e = NSEvent(cgEvent: cg) else { return }
      barsButton.scrollWheel(with: e)
      return
    }
    if args.first == "zoomslider", args.count > 1, let v = Double(args[1]) {
      // Tests: drag the Settings panel's zoom slider to v (opens the panel).
      if !(isPanelOpen && panel?.anchor === settingsButton) { showSettingsPanel() }
      DispatchQueue.main.async { [weak self] in
        guard let slider = self?.panel?.isaFind(NSSlider.self) else { return }
        slider.doubleValue = v
        slider.sendAction(slider.action, to: slider.target)
      }
      return
    }
    if args.first == "zoompress", args.count > 2, let code = UInt16(args[2]), let win = window {
      // Tests: a real key press through AppKit (menus, window, controller): zoompress <chars> <keyCode> [shift]
      let shift = args.count > 3 && args[3] == "shift"
      let chars = args[1] == "space" ? " " : args[1]
      if let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: shift ? [.shift] : [], timestamp: ProcessInfo.processInfo.systemUptime,
                                  windowNumber: win.windowNumber, context: nil, characters: chars,
                                  charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code) {
        NSApp.sendEvent(e)
      }
      return
    }
    if args.first == "zoomkeys", args.count > 2 {
      // Tests: set the zoom keys (mpv key names) as the Settings rows would.
      ISAZoomKeys.zoomIn = args[1]; ISAZoomKeys.zoomOut = args[2]
      return
    }
    // Test: the button's own click path (bar shown as a click would show it), without moving the mouse.
    if args.first == "clickbars" { mainWindow.showUI(); barsButton.sendAction(barsButton.action, to: barsButton.target); return }
    if args.first == "barsbutton", args.count > 1 {
      // Test: where the bars button is on screen (Quartz coordinates, top-left origin), to click it for real.
      // (the caller moves the mouse there first, which brings the bar up)
      guard let win = barsButton.window else { return }
      let r = win.convertToScreen(barsButton.convert(barsButton.bounds, to: nil))
      let top = NSScreen.screens.first?.frame.maxY ?? 0
      try? String(format: "%.0f %.0f\n", r.midX, top - r.midY).write(toFile: args[1], atomically: true, encoding: .utf8)
      return
    }
    if args.first == "probe", args.count > 1 {
      if args[1] == "off" { ViewLayer.isaProbeFlush(); ViewLayer.isaProbePath = nil } else { ViewLayer.isaProbePath = args[1] }
      return
    }
    if args.first == "subprobe", args.count > 1 {
      ViewLayer.isaSubProbe = nil
      if args[1] != "off" {
        FileManager.default.createFile(atPath: args[1], contents: nil)
        ViewLayer.isaSubProbe = FileHandle(forWritingAtPath: args[1])
      }
      return
    }
    if args.first == "occlusion", args.count > 1 {
      let visible = mainWindow.window?.occlusionState.contains(.visible) ?? false
      try? "visible=\(visible) async=\(mainWindow.videoView.videoLayer.isAsynchronous)".write(toFile: args[1], atomically: true, encoding: .utf8)
      return
    }
    if args.first == "panel", args.count > 1 {
      mainWindow.showUI()
      switch args[1] {
      case "audio": showAudioPanel()
      case "subs": showSubtitlePanel()
      case "speed": showSpeedPanel()
      case "settings": showSettingsPanel()
      default: closePanel()
      }
      return
    }
    if args.first == "knobtrace", args.count > 2, let seconds = Double(args[2]) {
      // Log the knob's on-screen position every screen refresh for `seconds`.
      var lines: [String] = []
      let start = CACurrentMediaTime()
      let path = args[1]
      let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] t in
        guard let self else { t.invalidate(); return }
        let now = CACurrentMediaTime() - start
        lines.append(String(format: "%.4f %.4f", now, self.seekBar.presentedFraction()))
        if now > seconds { t.invalidate(); try? lines.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8) }
      }
      RunLoop.main.add(timer, forMode: .common)
      return
    }
    if args.first == "fullscreen" { mainWindow.toggleWindowFullScreen(); return }
    if args.first == "onlinesubs" { mainWindow.menuActionHandler.menuFindOnlineSub(.dummy); return }
    if args.first == "center", args.count > 1, let center {
      // Press a centre button as a click would: `isa-ui center back|play|forward`.
      mainWindow.showUI()
      let button = ["back": center.backButton, "play": center.playButton, "forward": center.forwardButton][args[1]]
      if let button { button.flash(); _ = button.sendAction(button.action, to: button.target) }
      return
    }
    mainWindow.showUI()
    if ["hover", "press", "release"].contains(args.first ?? ""), args.count > 1, let f = Double(args[1]) {
      hoverFraction = f
      seekBar.simulate(hover: f, pressed: args.first == "press")
      updatePreview()
    } else if args.first == "hide" {
      mainWindow.hideUI(force: true)
    }
  }

  func hidePreview() {
    hoverFraction = nil
    previewView.isHidden = true
  }

  private func updatePreview() {
    guard let f = hoverFraction, let duration = player.info.videoDuration?.second, duration > 0,
          !isHiddenOrHasHiddenAncestor, let host = superview else {
      previewView.isHidden = true
      return
    }
    let time = duration * f
    var text = VideoTime(time).stringRepresentation
    if let chapter = player.info.getChapter(forVideoTime: VideoTime(time)), !chapter.title.isEmpty,
       player.info.chapters.count > 1 {
      text = chapter.title + "\n" + text
    }
    let preview = player.isaPreviews.preview(at: time)
    let image = preview.flatMap { crop($0.image) }

    // About a quarter of the window, so it is easy to read on a big screen.
    let s = scale
    let width = round(min(760, max(230, host.bounds.width * 0.25)))
    var aspect = 16.0 / 9.0
    if let image { aspect = Double(image.width) / Double(max(1, image.height)) }
    else {
      let (w, h) = player.videoSizeForDisplay
      if w > 0, h > 0 { aspect = Double(w) / Double(h) }
    }
    aspect = min(3.2, max(0.5, aspect))
    var size = NSSize(width: width, height: round(width / aspect))
    let maxHeight = max(80, host.bounds.height - frame.maxY - 40 * s)
    if size.height > maxHeight { size = NSSize(width: round(maxHeight * aspect), height: maxHeight) }

    let hasPicture = player.isaPreviews.isActive
    previewView.show(image: image, pending: !(preview?.exact ?? false), text: text, pictureSize: size, scale: s,
                     hasPicture: hasPicture)
    let centre = host.convert(NSPoint(x: seekBar.xInWindow(for: f), y: 0), from: nil).x
    let x = min(max(centre - previewView.frame.width / 2, 12 * s), host.bounds.width - previewView.frame.width - 12 * s)
    let seekTop = convert(seekBar.bandFrame, to: host).maxY
    previewView.setFrameOrigin(NSPoint(x: round(x), y: round(seekTop + 4 * s)))
    previewView.isHidden = false
  }

  /// With black bars removed, cut the same bars off the preview so the picture fills it.
  private func crop(_ image: CGImage) -> CGImage {
    guard player.info.isaBlackBars.enabled,
          let spec = player.mpv.getString(MPVOption.Video.videoCrop), !spec.isEmpty else { return image }
    // "WxH+X+Y" in source pixels.
    let parts = spec.split(whereSeparator: { "x+".contains($0) }).compactMap { Double($0) }
    let vw = Double(player.mpv.getInt(MPVProperty.videoParamsW)), vh = Double(player.mpv.getInt(MPVProperty.videoParamsH))
    guard parts.count == 4, vw > 0, vh > 0, player.mpv.getInt(MPVProperty.videoParamsRotate) == 0 else { return image }
    // video-params is the frame after the crop; the uncropped size is what the preview shows.
    let fullW = max(vw, parts[0] + parts[2]), fullH = max(vh, parts[1] + parts[3])
    let kx = Double(image.width) / fullW, ky = Double(image.height) / fullH
    let rect = CGRect(x: parts[2] * kx, y: parts[3] * ky, width: parts[0] * kx, height: parts[1] * ky).integral
    guard rect.width > 16, rect.height > 16 else { return image }
    return image.cropping(to: rect) ?? image
  }
}

// MARK: - Hooks in the player window

extension MainWindowController {
  /// Height of the bar for the current window width.
  var isaControlBarHeight: CGFloat {
    ISAControlBar.height(forWidth: window?.contentView?.bounds.width ?? 1150)
  }

  func isaInstallControlBar(in contentView: NSView) {
    guard ISAControlBar.enabled else { return }
    let bar = ISAControlBar(mainWindow: self)
    bar.translatesAutoresizingMaskIntoConstraints = false
    contentView.addSubview(bar, positioned: .above, relativeTo: oscFloatingView)
    contentView.addSubview(bar.previewView, positioned: .above, relativeTo: bar)
    if let center = bar.center {
      // Below the bar, so its panels and the seek preview cover the buttons, not the other way round.
      center.translatesAutoresizingMaskIntoConstraints = false
      contentView.addSubview(center, positioned: .below, relativeTo: bar)
      NSLayoutConstraint.activate([
        center.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
        center.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
        center.topAnchor.constraint(equalTo: contentView.topAnchor),
        center.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
      ])
    }
    let height = bar.heightAnchor.constraint(equalToConstant: isaControlBarHeight)
    NSLayoutConstraint.activate([
      bar.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
      bar.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
      bar.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
      height,
    ])
    isaControlBar = bar
    isaControlBarHeightConstraint = height
  }

  /// The window was resized, went full screen or moved to another screen.
  func isaControlBarWindowChanged() {
    guard let bar = isaControlBar else { return }
    let h = isaControlBarHeight
    if isaControlBarHeightConstraint?.constant != h { isaControlBarHeightConstraint?.constant = h }
    bar.needsLayout = true
    bar.center?.needsLayout = true
    bar.closePanel(animated: false)
    bar.assistantPanel?.place()
  }
}

// MARK: - Centre controls (back 15 s, play / pause, forward 15 s)

/// A round, see-through button for the middle of the picture: a dark tinted disc with a fine light
/// edge, so the film shows through it and the white icon still reads on bright and dark scenes.
/// Drawn by hand, no blur: a blur behind it would make the compositor re-filter every 4K frame.
final class ISACenterButton: NSControl {
  var symbols: [String] { didSet { if symbols != oldValue { crossFade(); needsDisplay = true } } }
  /// Icon height relative to the disc.
  var iconRatio: CGFloat = 0.42
  /// Which way the icon turns when clicked: -1 back, 1 forward, 0 no turn (play / pause).
  var spinDirection: CGFloat = 0
  private var hovering = false { didSet { animate() } }
  private var pressed = false { didSet { animate() } }
  private var hoverAmount: CGFloat = 0
  private var pressAmount: CGFloat = 0
  /// 1 right after a click, eases back to 0: turns the arrow and sends a ring out.
  private var kick: CGFloat = 0
  private var timer: Timer?
  private var lastTick: CFTimeInterval = 0

  init(symbols: [String], toolTip: String) {
    self.symbols = symbols
    super.init(frame: .zero)
    wantsLayer = true
    self.toolTip = toolTip
    setAccessibilityLabel(toolTip)
    setAccessibilityRole(.button)
  }

  required init?(coder: NSCoder) { fatalError() }

  private func crossFade() {
    guard window != nil, let layer else { return }
    let fade = CATransition()
    fade.type = .fade
    fade.duration = 0.16
    layer.add(fade, forKey: "isa.symbol")
  }

  private func animate() {
    guard timer == nil else { return }
    lastTick = CACurrentMediaTime()
    let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
      guard let self else { timer.invalidate(); return }
      if !self.step() { timer.invalidate(); self.timer = nil }
      self.needsDisplay = true
    }
    timer = t
    RunLoop.main.add(t, forMode: .common)
  }

  private func step() -> Bool {
    let now = CACurrentMediaTime()
    let dt = CGFloat(min(0.05, now - lastTick))
    lastTick = now
    var moving = false
    func ease(_ v: inout CGFloat, _ target: CGFloat, _ time: CGFloat) {
      v += (target - v) * (1 - exp(-dt / time))
      if abs(target - v) < 0.004 { v = target } else { moving = true }
    }
    ease(&hoverAmount, hovering ? 1 : 0, hovering ? 0.06 : 0.14)
    ease(&pressAmount, pressed ? 1 : 0, pressed ? 0.03 : 0.1)
    ease(&kick, 0, 0.11)
    return moving
  }

  /// Played after a click (also from the keyboard test hook).
  func flash() {
    kick = 1
    animate()
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    // Only the disc itself is clickable, not the square around it.
    guard !isHidden, let superview else { return nil }
    let p = convert(point, from: superview)
    let r = min(bounds.width, bounds.height) / 2
    return hypot(p.x - bounds.midX, p.y - bounds.midY) <= r ? self : nil
  }

  override func updateTrackingAreas() {
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                   owner: self, userInfo: nil))
  }

  override func mouseEntered(with event: NSEvent) { hovering = true }
  override func mouseExited(with event: NSEvent) { hovering = false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }

  override func mouseDown(with event: NSEvent) {
    pressed = true
    while let e = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
      let inside = hitTest(superview?.convert(e.locationInWindow, from: nil) ?? .zero) != nil
      if e.type == .leftMouseUp {
        pressed = false
        if inside { flash(); sendAction(action, to: target) }
        break
      }
      pressed = inside
    }
  }

  override func draw(_ dirtyRect: NSRect) {
    let full = min(bounds.width, bounds.height)
    let center = NSPoint(x: bounds.midX, y: bounds.midY)
    // Ring that spreads out after a click.
    if kick > 0.01 {
      let rr = full / 2 * (0.86 + 0.14 * (1 - kick))
      let ring = NSBezierPath(ovalIn: NSRect(x: center.x - rr, y: center.y - rr, width: rr * 2, height: rr * 2))
      ring.lineWidth = max(1, full * 0.02)
      NSColor(white: 1, alpha: 0.35 * kick).setStroke()
      ring.stroke()
    }
    let d = full * 0.86 * (1 + 0.05 * hoverAmount - 0.06 * pressAmount)
    let disc = NSBezierPath(ovalIn: NSRect(x: center.x - d / 2, y: center.y - d / 2, width: d, height: d))
    // Dark see-through glass, a touch lighter at the top. `backdrop` 0 = icons only.
    let b = CGFloat(ISACenterControls.backdrop), glass = min(1, b / 0.22)
    if b > 0 || hoverAmount > 0.01 {
      NSColor(white: 0, alpha: b + 0.1 * hoverAmount + 0.08 * pressAmount).setFill()
      disc.fill()
      NSGradient(colors: [NSColor(white: 1, alpha: 0.09 * glass + 0.06 * hoverAmount), NSColor(white: 1, alpha: 0.01)])?
        .draw(in: disc, angle: -90)
      disc.lineWidth = max(1, full * 0.011)
      NSColor(white: 1, alpha: 0.2 * glass + 0.2 * hoverAmount).setStroke()
      disc.stroke()
    }

    let config = NSImage.SymbolConfiguration(pointSize: full * iconRatio * (1 + 0.04 * hoverAmount - 0.08 * pressAmount),
                                             weight: .semibold)
    guard let image = NSImage.sf(symbols, withConfiguration: config) else { return }
    let s = image.size
    let tinted = NSImage(size: s, flipped: false) { r in
      image.draw(in: r)
      NSColor.white.set()
      r.fill(using: .sourceAtop)
      return true
    }
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(white: 0, alpha: 0.45)
    shadow.shadowBlurRadius = full * 0.06
    shadow.shadowOffset = NSSize(width: 0, height: -full * 0.01)
    shadow.set()
    let turn = NSAffineTransform()
    turn.translateX(by: center.x, yBy: center.y)
    // A short turn in the arrow's own direction (a clockwise arrow turns clockwise).
    turn.rotate(byDegrees: -spinDirection * 28 * kick)
    turn.concat()
    tinted.draw(in: NSRect(x: -s.width / 2, y: -s.height / 2, width: s.width, height: s.height),
                from: .zero, operation: .sourceOver, fraction: 0.96 + 0.04 * hoverAmount)
    NSGraphicsContext.restoreGraphicsState()
  }
}

/// The three big buttons in the middle of the picture. Fades in and out with the control bar.
final class ISACenterControls: NSView {
  // Settings (Settings panel → Centre buttons), saved for every video.
  private static let d = UserDefaults.standard
  /// Show the buttons at all.
  static var enabled: Bool {
    get { d.object(forKey: "isaCenterControls") as? Bool ?? true }
    set { d.set(newValue, forKey: "isaCenterControls") }
  }
  /// How far back / forward a skip goes (centre buttons and the bar's skip buttons).
  static let skipChoices: [Double] = [5, 10, 15, 30]
  static var skipSeconds: Double {
    get { let v = d.double(forKey: "isaSkipSeconds"); return skipChoices.contains(v) ? v : 15 }
    set { d.set(newValue, forKey: "isaSkipSeconds") }
  }
  /// Button size relative to the standard.
  static let sizeChoices: [(name: String, value: Double)] = [("Small", 0.75), ("Medium", 1.0), ("Large", 1.25)]
  static var sizeFactor: Double {
    get { let v = d.double(forKey: "isaCenterSize"); return sizeChoices.contains { $0.value == v } ? v : 1.0 }
    set { d.set(newValue, forKey: "isaCenterSize") }
  }
  /// Darkness of the round background, 0 (icons only) ... 0.6.
  static var backdrop: Double {
    get { d.object(forKey: "isaCenterBackdrop") == nil ? 0.22 : min(0.6, max(0, d.double(forKey: "isaCenterBackdrop"))) }
    set { d.set((newValue * 100).rounded() / 100, forKey: "isaCenterBackdrop") }
  }
  static func skipSymbols(back: Bool) -> [String] {
    let n = Int(skipSeconds)
    return back ? ["gobackward.\(n)", "gobackward"] : ["goforward.\(n)", "goforward"]
  }

  let backButton = ISACenterButton(symbols: ISACenterControls.skipSymbols(back: true), toolTip: "Back")
  let playButton = ISACenterButton(symbols: ["play.fill"], toolTip: "Play / Pause (Space)")
  let forwardButton = ISACenterButton(symbols: ISACenterControls.skipSymbols(back: false), toolTip: "Forward")
  /// Hidden when the window is too small for them or nothing is playing.
  private let row = NSView()
  var buttons: [ISACenterButton] { [backButton, playButton, forwardButton] }

  /// Buttons the mouse may be over right now (for the window's click and hide-timer checks).
  var shownButtons: [NSView] { isHidden || alphaValue < 0.05 || row.isHidden ? [] : buttons }

  /// Settings changed: new icons, size and look.
  func settingsChanged() {
    backButton.symbols = ISACenterControls.skipSymbols(back: true)
    forwardButton.symbols = ISACenterControls.skipSymbols(back: false)
    let skip = Int(ISACenterControls.skipSeconds)
    backButton.toolTip = "Back \(skip) seconds"
    forwardButton.toolTip = "Forward \(skip) seconds"
    buttons.forEach { $0.needsDisplay = true }
    needsLayout = true
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.masksToBounds = false
    addSubview(row)
    backButton.spinDirection = -1
    forwardButton.spinDirection = 1
    playButton.iconRatio = 0.4
    backButton.iconRatio = 0.46
    forwardButton.iconRatio = 0.46
    buttons.forEach { row.addSubview($0) }
    settingsChanged()
  }

  required init?(coder: NSCoder) { fatalError() }

  // Only the discs take clicks; the rest of the area belongs to the picture (click = pause etc.).
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard !isHidden, !row.isHidden else { return nil }
    let p = convert(point, from: superview)
    for b in buttons { if let hit = b.hitTest(convert(p, to: row)) { return hit } }
    return nil
  }

  func update(paused: Bool, active: Bool) {
    playButton.symbols = [paused ? "play.fill" : "pause.fill"]
    row.isHidden = !ISACenterControls.enabled || !active || bounds.width < 340 || bounds.height < 220
  }

  /// Width covered on the right (the assistant panel).
  var rightInset: CGFloat = 0 { didSet { if rightInset != oldValue { needsLayout = true } } }

  override func layout() {
    super.layout()
    // Same scale as the bar, so both grow together from a small window to a 6K screen.
    let s = ISAControlBar.scale(forWidth: bounds.width) * CGFloat(ISACenterControls.sizeFactor)
    let play = round(78 * s), skip = round(60 * s), gap = round(46 * s)
    let width = skip * 2 + play + gap * 2
    // In the middle of the picture, nudged up a little so it stays clear of the bar.
    let barHeight = ISAControlBar.height(forWidth: bounds.width)
    let cy = round(bounds.midY + min(barHeight * 0.25, 24 * s))
    // With the assistant panel open on the right, centre them in the picture left of it.
    let cx = (bounds.width - rightInset) / 2
    row.frame = NSRect(x: round(cx - width / 2), y: round(cy - play / 2), width: width, height: play)
    backButton.frame = NSRect(x: 0, y: (play - skip) / 2, width: skip, height: skip)
    playButton.frame = NSRect(x: skip + gap, y: 0, width: play, height: play)
    forwardButton.frame = NSRect(x: skip + gap + play + gap, y: (play - skip) / 2, width: skip, height: skip)
  }
}


// MARK: - Tests: every visible text

enum ISAUIText {
  private static func texts(in view: NSView, _ out: inout [String]) {
    if view.isHidden { return }
    switch view {
    case let v as NSPopUpButton: out += v.itemTitles
    case let v as NSButton: out.append(v.title); if let a = v.alternateTitle as String?, !a.isEmpty { out.append(a) }
    case let v as NSTextField: out.append(v.stringValue); out.append(v.placeholderString ?? "")
    case let v as NSTextView: out.append(v.string)
    case let v as NSTabView: v.tabViewItems.forEach { out.append($0.label); if let tv = $0.view { texts(in: tv, &out) } }
    case let v as NSSegmentedControl: (0..<v.segmentCount).forEach { out.append(v.label(forSegment: $0) ?? "") }
    default: break
    }
    if let tip = view.toolTip { out.append(tip) }
    if let t = view as? NSTableView {
      for r in 0..<min(t.numberOfRows, 200) {
        for c in 0..<t.numberOfColumns { if let cell = t.view(atColumn: c, row: r, makeIfNecessary: true) { texts(in: cell, &out) } }
      }
    }
    view.subviews.forEach { texts(in: $0, &out) }
  }
  private static func menu(_ m: NSMenu, _ path: String, _ out: inout [String]) {
    m.update()
    for item in m.items where !item.isSeparatorItem && !item.isHidden {
      out.append("menu \(path)>\(item.title)\t\(item.title)")
      if let tip = item.toolTip { out.append("menu \(path)>\(item.title)\t\(tip)") }
      if let sub = item.submenu { menu(sub, path + ">" + item.title, &out) }
    }
  }
  private static func add(_ place: String, _ list: [String], _ out: inout [String]) {
    for t in list where !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      out.append("\(place)\t\(t.replacingOccurrences(of: "\n", with: " "))")
    }
  }
  static func dump(to path: String) {
    var out: [String] = []
    if let m = NSApp.mainMenu { menu(m, "", &out) }
    for w in NSApp.windows where w.isVisible {
      var t: [String] = [w.title]; if let v = w.contentView { texts(in: v, &t) }; add("window \(w.title)", t, &out)
    }
    let welcome = PlayerCore.newPlayerCore.initialWindow!
    welcome.showWindow(nil)
    if let v = welcome.window?.contentView { var t: [String] = []; texts(in: v, &t); add("welcome", t, &out) }
    welcome.close()
    let delegate = AppDelegate.shared
    let about = delegate.aboutWindow
    about.showWindow(nil)
    if let v = about.window?.contentView { var t: [String] = []; texts(in: v, &t); add("about", t, &out) }
    about.close()
    let settings = SettingsWindow.default
    settings.show()
    for i in settings.pages.indices {
      settings.loadPage(at: i)
      settings.layoutIfNeeded()
      var t: [String] = []; if let v = settings.contentView { texts(in: v, &t) }
      add("settings page \(i)", t, &out)
    }
    settings.close()
    let old = delegate.preferenceWindowController
    old.showWindow(nil)
    for name in ["PrefGeneralViewController", "PrefUIViewController", "PrefCodecViewController", "PrefSubViewController",
                 "PrefNetworkViewController", "PrefControlViewController", "PrefKeyBindingViewController",
                 "PrefAdvancedViewController", "PrefPluginViewController", "PrefUtilsViewController"] {
      _ = old.openPreferenceView(withNibName: name)
      var t: [String] = []; if let v = old.window?.contentView { texts(in: v, &t) }
      add("old settings \(name)", t, &out)
    }
    old.close()
    try? out.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
  }
}
