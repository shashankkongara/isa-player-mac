//
//  ISABarParts.swift
//  ISA Player
//
//  Building blocks of the playback bar: icons, buttons, sliders (ISABarSlider), the floating panel and the
//  small name tag shown over a button. ISABarFace puts them together.
//
//  Nothing here blurs or filters the film: panels are plain translucent colours, and every glow is
//  a small picture drawn once, so a 4K frame costs the same with the bar up as without it.
//

import Cocoa

// MARK: - Icons

/// The bar's own line icons (24 × 24 grid, 1.8 wide strokes), drawn from SVG at any size.
enum ISABarGlyph: Hashable {
  case play, pause, back(Int), forward(Int), volume, volumeLow, muted, subtitles, subtitlesOn, audio, speed, isa
  /// Fill screen: with arrows (panel layouts) or a filled picture (title layouts); `on` = filled now.
  case fillArrows(on: Bool), fillPicture(on: Bool)
  case fullScreen, exitFullScreen, next, settings, pip
  /// Favorite scenes: a star, filled while a scene is being marked.
  case scene(on: Bool)

  private var body: String {
    switch self {
    case .play: #"<path d="M7.5 4.8v14.4c0 .8.9 1.3 1.6.9l11.2-7.2c.6-.4.6-1.4 0-1.8L9.1 3.9c-.7-.4-1.6.1-1.6.9z" fill="INK" stroke="none"/>"#
    case .pause: #"<rect x="6.5" y="5" width="3.8" height="14" rx="1.2" fill="INK" stroke="none"/><rect x="13.7" y="5" width="3.8" height="14" rx="1.2" fill="INK" stroke="none"/>"#
    case .back: #"<path d="M4.5 12a7.5 7.5 0 1 0 2.6-5.7"/><path d="M4 3.8v4.2h4.2"/>"#
    case .forward: #"<path d="M19.5 12a7.5 7.5 0 1 1-2.6-5.7"/><path d="M20 3.8v4.2h-4.2"/>"#
    case .volume: #"<path d="M4 9.5h3l4.5-4v13l-4.5-4H4z"/><path d="M15 9a4 4 0 0 1 0 6"/><path d="M17.5 6.5a7.5 7.5 0 0 1 0 11"/>"#
    case .volumeLow: #"<path d="M4 9.5h3l4.5-4v13l-4.5-4H4z"/><path d="M15 9a4 4 0 0 1 0 6"/>"#
    case .muted: #"<path d="M4 9.5h3l4.5-4v13l-4.5-4H4z"/><path d="M15.5 9.5l5 5M20.5 9.5l-5 5"/>"#
    case .subtitles: #"<rect x="3" y="5" width="18" height="14" rx="3"/><path d="M7 12h4M13.5 12H17M7 15.5h7"/>"#
    case .subtitlesOn: #"<path fill="INK" fill-rule="evenodd" stroke="none" d="M6 4.1h12a3.9 3.9 0 0 1 3.9 3.9v8a3.9 3.9 0 0 1-3.9 3.9H6A3.9 3.9 0 0 1 2.1 16V8A3.9 3.9 0 0 1 6 4.1zM7 11.1a.9.9 0 0 0 0 1.8h4a.9.9 0 0 0 0-1.8zM13.5 11.1a.9.9 0 0 0 0 1.8H17a.9.9 0 0 0 0-1.8zM7 14.6a.9.9 0 0 0 0 1.8h7a.9.9 0 0 0 0-1.8z"/>"#
    case .audio: #"<path d="M4 10v4M8 7v10M12 4.5v15M16 8v8M20 10.5v3"/>"#
    case .speed: #"<path d="M5 17.5a8 8 0 1 1 14 0"/><path d="M12 14l3.5-4.5"/>"#
    case .isa: #"<path d="M11 4l1.9 5.1L18 11l-5.1 1.9L11 18l-1.9-5.1L4 11l5.1-1.9z"/><path d="M19 16v4M17 18h4"/>"#
    case .fillArrows(let on):
      on ? #"<rect x="3" y="6" width="18" height="12" rx="2.5"/><path d="M6 10l2 2-2 2M18 10l-2 2 2 2"/>"#
         : #"<rect x="3" y="6" width="18" height="12" rx="2.5"/><path d="M8 10l-2 2 2 2M16 10l2 2-2 2"/>"#
    case .fillPicture(let on):
      on ? #"<rect x="3" y="6" width="18" height="12" rx="2.5"/><rect x="5.2" y="8.2" width="13.6" height="7.6" rx="1" fill="INK" stroke="none"/>"#
         : #"<rect x="3" y="6" width="18" height="12" rx="2.5"/><rect x="8" y="10" width="8" height="4" rx="1" fill="INK"/>"#
    case .fullScreen: #"<path d="M4 9V5h4M16 5h4v4M20 15v4h-4M8 19H4v-4"/>"#
    case .exitFullScreen: #"<path d="M8 5v4H4M20 9h-4V5M16 19v-4h4M4 15h4v4"/>"#
    case .next: #"<path d="M6 5.5v13l10-6.5z" fill="INK"/><path d="M19 5v14" stroke-width="2.2"/>"#
    case .settings: #"<path d="M4 7h9M17 7h3M4 17h3M11 17h9"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>"#
    case .scene(let on): #"<path d="M12 3.6l2.5 5.2 5.7.8-4.1 4 1 5.6-5.1-2.7-5.1 2.7 1-5.6-4.1-4 5.7-.8z""# + (on ? #" fill="INK"/>"# : "/>")
    case .pip: #"<rect x="3" y="5" width="18" height="14" rx="2.5"/><rect x="12" y="12" width="6.5" height="4.5" rx="1" fill="INK"/>"#
    }
  }

  private struct Key: Hashable { let glyph: ISABarGlyph; let ink: String; let line: CGFloat }
  private static var cache: [Key: NSImage] = [:]

  private func image(_ color: NSColor, line: CGFloat) -> NSImage? {
    let ink = "#" + ISABarPalette.hexString(color)
    let key = Key(glyph: self, ink: ink, line: line)
    if let i = Self.cache[key] { return i }
    if Self.cache.count > 600 { Self.cache.removeAll() }   // colours tried out on the wheel
    // Drawn from a 240-point picture so that it stays sharp however it is rasterised.
    let svg = #"<svg xmlns="http://www.w3.org/2000/svg" width="240" height="240" viewBox="0 0 24 24" fill="none" stroke="INK" stroke-width="WIDTH" stroke-linecap="round" stroke-linejoin="round">"#
      .replacingOccurrences(of: "WIDTH", with: String(format: "%.2f", 1.8 * line)) + body + "</svg>"
    guard let image = NSImage(data: Data(svg.replacingOccurrences(of: "INK", with: ink).utf8)) else { return nil }
    Self.cache[key] = image
    return image
  }

  /// `line`: thickness of the lines, 1 = as designed. `turn`: degrees, counter-clockwise (the number stays upright).
  func draw(center: NSPoint, size: CGFloat, color: NSColor, alpha: CGFloat, line: CGFloat = 1, turn: CGFloat = 0) {
    let r = NSRect(x: center.x - size / 2, y: center.y - size / 2, width: size, height: size)
    NSGraphicsContext.saveGraphicsState()
    if turn != 0 {
      let t = NSAffineTransform()
      t.translateX(by: center.x, yBy: center.y)
      t.rotate(byDegrees: turn)
      t.translateX(by: -center.x, yBy: -center.y)
      t.concat()
    }
    image(color, line: line)?.draw(in: r, from: .zero, operation: .sourceOver, fraction: alpha, respectFlipped: true, hints: nil)
    NSGraphicsContext.restoreGraphicsState()
    // The number inside the skip arrows.
    let number: Int
    switch self {
    case .back(let n), .forward(let n): number = n
    default: return
    }
    let font = NSFont.systemFont(ofSize: size * 7.2 / 24, weight: .bold)
    let text = NSAttributedString(string: "\(number)", attributes: [.font: font, .foregroundColor: color.withAlphaComponent(alpha)])
    // Baseline 3.3 grid units under the centre, where the digits are optically centred in the arrow.
    let w = text.size().width
    let baseline = center.y - font.capHeight / 2 - size * 0.8 / 24
    text.draw(at: NSPoint(x: center.x - w / 2, y: baseline + font.descender))
  }
}

// MARK: - Button

final class ISABarButton: NSControl {
  enum Look: Equatable {
    /// Icon (or `text`) with a round highlight.
    case icon
    /// Icon with its name underneath.
    case labelled
    /// Box with icon, name and value; `accented`: Ask Isa, with the soft accent tint unless another look was chosen.
    case chip(accented: Bool)
    /// Part of a capsule: icon, name and value without a box of its own.
    case segment
    /// The round accent-coloured play button.
    case play
  }

  struct Skin: Equatable {
    var ink: NSColor = .white
    var softInk: NSColor = ISABarPalette.hex(0xC3C8CE)
    var fill: NSColor = NSColor(white: 1, alpha: 0.07)
    var edge: NSColor = NSColor(white: 1, alpha: 0.24)
    var palette = ISABarPalette.brightBlue
    /// Play button: radial (panel layouts) or diagonal (title layouts) gradient.
    var radial = true
    var glowRadius: CGFloat = 0
    var glowAlpha: CGFloat = 0
    /// Width of a box's edge.
    var line: CGFloat = 1
    /// A background also behind buttons that have none by design.
    var boxed = false
    /// Background in the accent's colours with this strength, instead of `fill`.
    var tint: CGFloat?
    /// Colour of the icon (nil: like the text).
    var icon: NSColor?
    /// Colours of a button that is on, and of what is written on it; nil: a light shade.
    var lit: [NSColor]?
    var litInk: NSColor = .white
    var fontDesign: NSFontDescriptor.SystemDesign = .default
    var fontWeight: NSFont.Weight?
    var iconLine: CGFloat = 1
  }

  var look: Look = .icon { didSet { if look != oldValue { needsDisplay = true } } }
  var skin = Skin() { didSet { if skin != oldValue { needsDisplay = true } } }
  var glyph: ISABarGlyph {
    didSet {
      guard glyph != oldValue else { return }
      if look == .play, theme == nil { startWave(from: oldValue) } else { startSwap(from: oldValue) }
      if look == .play { onActs?(self) }
      needsDisplay = true
    }
  }
  /// Shown instead of the icon when set (e.g. "1.5×" on the speed button).
  var text: String? { didSet { if text != oldValue { crossFade(); needsDisplay = true } } }
  var label = "" { didSet { if label != oldValue { needsDisplay = true } } }
  var value: String? { didSet { if value != oldValue { crossFade(); needsDisplay = true } } }
  var iconSize: CGFloat = 20 { didSet { if iconSize != oldValue { needsDisplay = true } } }
  var fontSize: CGFloat = 15 { didSet { if fontSize != oldValue { needsDisplay = true } } }
  var cornerRadius: CGFloat = 12 { didSet { if cornerRadius != oldValue { needsDisplay = true } } }
  /// Room around the play disc for its glow (not clickable).
  var bleed: CGFloat = 0 { didSet { if bleed != oldValue { needsDisplay = true } } }
  /// Highlighted (feature on, or its panel open).
  var isOn = false { didSet { if isOn != oldValue { animate() } } }
  override var isEnabled: Bool { didSet { if isEnabled != oldValue { needsDisplay = true } } }

  /// Name and key for the tag over the button.
  var tip = "" { didSet { setAccessibilityLabel(tip) } }
  var tipKey: String?
  /// Mouse on the button (true) or gone.
  var onHover: ((ISABarButton, Bool) -> Void)?

  private var hovering = false { didSet { if hovering != oldValue { animate(); onHover?(self, hovering) } } }
  private var pressed = false { didSet { animate() } }

  /// A character theme draws everything but the icon and text; these follow its heat.
  struct Themed: Equatable {
    var heat = 0.0
    var ink = NSColor.white
    var glow = NSColor.clear
    /// Extra dark behind it while light passes under, 0…1.
    var shade = 0.0
    /// Dark ink on a pale surface: a light edge instead of a dark shadow.
    var pale = false
    /// Pushed down, in points.
    var down: CGFloat = 0
  }
  var theme: Themed? {
    didSet {
      guard theme != oldValue else { return }
      if let a = theme, let b = oldValue, abs(a.heat - b.heat) < 0.008, abs(a.down - b.down) < 0.05, abs(a.shade - b.shade) < 0.02, a.pale == b.pale, a.ink == b.ink { theme = b; return }
      needsDisplay = true
    }
  }
  var isHovered: Bool { hovering && isEnabled }
  var isPressed: Bool { pressed }
  /// Clicked, at this point in the superview.
  var onPressed: ((ISABarButton, NSPoint) -> Void)?
  /// Did its job without a click (a key): play turned to pause, a skip.
  var onActs: ((ISABarButton) -> Void)?
  /// Centre of the icon in the superview.
  var iconX: CGFloat {
    guard case .chip(let accented) = look else { return frame.midX }
    var p = rowPieces(rowScale, name: showsName, accented: accented)
    if p.width > rowRoom { p.width = rowRoom }
    return frame.midX - p.width / 2 + iconSize * rowScale / 2
  }

  /// Icon and text together, in the superview.
  var contentFrame: NSRect {
    var w = iconSize, h = iconSize
    switch look {
    case .icon, .play: if let text { w = max(w, (text as NSString).size(withAttributes: [.font: font(fontSize, .semibold, digits: true)]).width) }
    case .labelled:
      let name = (label as NSString).size(withAttributes: [.font: font(fontSize, .medium)])
      w = max(w, min(name.width, coreFrame.width - 4))
      h = iconSize * (1 + 5 / 26) + ceil(name.height)
    case .chip, .segment:
      var accented = false
      if case .chip(let a) = look { accented = a }
      w = min(rowPieces(rowScale, name: showsName, accented: accented).width, rowRoom)
    }
    return NSRect(x: frame.midX - w / 2, y: frame.midY - h / 2, width: w, height: h)
  }

  // Eased 0...1 values, so hover, press and "on" fade instead of snapping.
  private var hoverAmount: CGFloat = 0
  private var pressAmount: CGFloat = 0
  private var onAmount: CGFloat = 0
  private var timer: Timer?
  private var lastTick: CFTimeInterval = 0

  init(_ glyph: ISABarGlyph, tag: Int = 0, tip: String, key: String? = nil) {
    self.glyph = glyph
    super.init(frame: .zero)
    wantsLayer = true
    self.tag = tag
    self.tip = tip
    tipKey = key
    setAccessibilityLabel(tip)
    setAccessibilityRole(.button)
    NotificationCenter.default.addObserver(self, selector: #selector(swapsReleased), name: .isaBarSwapsReleased, object: nil)
  }

  required init?(coder: NSCoder) { fatalError() }

  override var mouseDownCanMoveWindow: Bool { false }

  /// Hover highlight without a mouse (tests, and the pictures in Settings).
  func simulateHover(_ on: Bool) { pinned = on; hovering = on }
  private var pinned = false

  private func crossFade() {
    guard window != nil, let layer, !isHiddenOrHasHiddenAncestor else { return }
    let fade = CATransition()
    fade.type = .fade
    fade.duration = 0.16
    layer.add(fade, forKey: "isa.symbol")
  }

  /// Effects on the buttons (the play button's wave of light, the skip arrows' turn).
  static var effectsOn: Bool { ISABarSlider.animationsOn && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  // Play and pause: a wave of light runs through the disc while one icon springs into the other.
  private var wave: (from: ISABarGlyph, start: CFTimeInterval)?
  private static let waveTime: CFTimeInterval = 0.65
  // Back and forward: the arrow turns and swings back.
  private var kick: (degrees: CGFloat, start: CFTimeInterval)?
  private static let kickTime: CFTimeInterval = 0.5

  private func startWave(from old: ISABarGlyph) {
    guard ISABarButton.effectsOn, window != nil, !isHiddenOrHasHiddenAncestor else { crossFade(); return }
    wave = (old, CACurrentMediaTime())
    animate()
  }

  // Any other button that changes (Full screen and Exit): the old face shrinks away while the new one grows in.
  private var swap: (glyph: ISABarGlyph, label: String, start: CFTimeInterval)?
  private var swapWaits = false
  private static let swapTime: CFTimeInterval = 0.42
  /// While the window changes size the main thread is busy: changes of face wait until it is done.
  static var holdSwaps = false { didSet { if !holdSwaps, oldValue { NotificationCenter.default.post(name: .isaBarSwapsReleased, object: nil) } } }

  private func startSwap(from old: ISABarGlyph) {
    guard ISABarButton.effectsOn, window != nil, !isHiddenOrHasHiddenAncestor else { crossFade(); return }
    swap = (swapWaits ? swap?.glyph ?? old : old, label, CACurrentMediaTime())
    swapWaits = ISABarButton.holdSwaps
    animate()
  }

  @objc private func swapsReleased() {
    guard swapWaits, let w = swap else { return }
    swapWaits = false
    swap = (w.glyph, w.label, CACurrentMediaTime())
    animate()
  }

  /// Draws `face` (icon and name), or both faces while one turns into the other.
  private func withSwap(_ face: () -> Void) {
    guard let w = swap, let ctx = NSGraphicsContext.current?.cgContext else { face(); return }
    let t = swapWaits ? 0 : min(1, CGFloat((CACurrentMediaTime() - w.start) / Self.swapTime))
    func layer(_ alpha: CGFloat, _ scale: CGFloat, _ draw: () -> Void) {
      guard alpha > 0.005 else { return }
      ctx.saveGState()
      ctx.setAlpha(alpha)
      ctx.beginTransparencyLayer(auxiliaryInfo: nil)
      ctx.translateBy(x: core.midX, y: core.midY)
      ctx.scaleBy(x: scale, y: scale)
      ctx.translateBy(x: -core.midX, y: -core.midY)
      draw()
      ctx.endTransparencyLayer()
      ctx.restoreGState()
    }
    func smooth(_ x: CGFloat) -> CGFloat { let x = min(1, max(0, x)); return x * x * (3 - 2 * x) }
    let out = smooth(t / 0.55), into = smooth((t - 0.3) / 0.7)
    layer(1 - out, 1 - 0.14 * out) { shown = (w.glyph, w.label); face(); shown = nil }
    layer(into, 0.86 + 0.14 * into, face)
  }
  /// The old face while it is being drawn.
  private var shown: (glyph: ISABarGlyph, label: String)?

  func turn(_ degrees: CGFloat) {
    guard ISABarButton.effectsOn, window != nil, !isHiddenOrHasHiddenAncestor else { return }
    kick = (degrees, CACurrentMediaTime())
    onActs?(self)
    animate()
  }

  private var turned: CGFloat {
    guard let kick else { return 0 }
    let t = CGFloat((CACurrentMediaTime() - kick.start) / Self.kickTime)
    return t >= 1 ? 0 : kick.degrees * sin(.pi * pow(t, 0.6)) * (1 - t * 0.4)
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
    ease(&hoverAmount, hovering && isEnabled ? 1 : 0, hovering ? 0.05 : 0.12)
    ease(&pressAmount, pressed ? 1 : 0, pressed ? 0.03 : 0.09)
    ease(&onAmount, isOn ? 1 : 0, 0.08)
    if let w = wave { if now - w.start < Self.waveTime { moving = true } else { wave = nil } }
    if let w = swap, !swapWaits { if now - w.start < Self.swapTime { moving = true } else { swap = nil } }
    if let k = kick { if now - k.start < Self.kickTime { moving = true } else { kick = nil } }
    return moving
  }

  private var core: NSRect { bounds.insetBy(dx: bleed, dy: bleed) }
  /// The visible button in the superview's coordinates (without the glow's room).
  var coreFrame: NSRect { frame.insetBy(dx: bleed, dy: bleed) }

  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let superview, super.hitTest(point) != nil else { return nil }
    let p = convert(point, from: superview)
    if look == .play { return hypot(p.x - bounds.midX, p.y - bounds.midY) <= core.width / 2 ? self : nil }
    return core.contains(p) ? self : nil
  }

  override func updateTrackingAreas() {
    // Replaced only when it changed, so the highlight doesn't flicker while the mouse rests on the button.
    if trackingAreas.count == 1, trackingAreas[0].rect == core { return }
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: core, options: [.mouseEnteredAndExited, .activeAlways],
                                   owner: self, userInfo: nil))
  }

  override func mouseEntered(with event: NSEvent) { hovering = true }
  override func mouseExited(with event: NSEvent) { if !pinned { hovering = false } }
  override func viewDidHide() { super.viewDidHide(); hovering = false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  /// Scroll wheel / trackpad over the button (the Fill screen button zooms). When set, scrolling
  /// here never reaches the window (no volume or seek change).
  var onScroll: ((NSEvent) -> Void)?

  override func scrollWheel(with event: NSEvent) {
    guard let onScroll else { super.scrollWheel(with: event); return }
    onScroll(event)
  }

  /// A right click on the button; not set: left to the bar (quick settings).
  var onRightClick: (() -> Void)?
  override func rightMouseDown(with event: NSEvent) { if onRightClick == nil { super.rightMouseDown(with: event) } }
  override func rightMouseUp(with event: NSEvent) {
    guard let onRightClick else { return super.rightMouseUp(with: event) }
    onRightClick()
  }

  override func mouseDown(with event: NSEvent) {
    guard isEnabled else { return }
    pressed = true
    // Follow the mouse until it is released; act only when released inside the button.
    while let e = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
      let inside = core.contains(convert(e.locationInWindow, from: nil))
      if e.type == .leftMouseUp {
        pressed = false
        if inside {
          onPressed?(self, superview?.convert(e.locationInWindow, from: nil) ?? .zero)
          sendAction(action, to: target)
        }
        break
      }
      pressed = inside
    }
  }

  // MARK: Drawing

  private var grow: CGFloat { 1 + 0.06 * hoverAmount - 0.1 * pressAmount }
  private var alpha: CGFloat { (isEnabled ? 1 : 0.35) * (1 - 0.3 * pressAmount) }
  private var highlight: NSColor { skin.ink.withAlphaComponent(max(hoverAmount * 0.12, skin.lit == nil ? onAmount * 0.17 : 0) + pressAmount * 0.04) }
  /// A colour on the button, changed while the button is on so that it stays readable.
  private func onLit(_ c: NSColor) -> NSColor { if let theme { return theme.ink }; return skin.lit == nil || onAmount < 0.01 ? c : ISABarPalette.mix(c, skin.litInk, onAmount) }
  private var iconInk: NSColor { theme?.ink ?? onLit(skin.icon ?? skin.ink) }

  private func font(_ size: CGFloat, _ weight: NSFont.Weight, digits: Bool = false) -> NSFont {
    let w = skin.fontWeight ?? weight
    let f = digits ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: w) : NSFont.systemFont(ofSize: size, weight: w)
    guard skin.fontDesign != .default, let d = f.fontDescriptor.withDesign(skin.fontDesign) else { return f }
    return NSFont(descriptor: d, size: size) ?? f
  }

  override func draw(_ dirtyRect: NSRect) {
    if let theme { drawThemed(theme); return }
    switch look {
    case .icon: drawIconBackground(); withSwap { drawIcon() }
    case .labelled: drawBackground(roundedCore, boxed: skin.boxed); withSwap { drawLabelled() }
    case .chip(let accented): drawBackground(roundedCore, boxed: true); withSwap { drawRow(accented: accented) }
    case .segment: drawSegmentBackground(); withSwap { drawRow(accented: false) }
    case .play: drawPlay()
    }
  }

  /// Icon and text alone, over the theme's own surface: a dark shadow keeps them readable on fire.
  private func drawThemed(_ t: Themed) {
    guard let ctx = NSGraphicsContext.current?.cgContext else { return }
    let face = { [self] in
      switch look {
      case .icon: drawIcon()
      case .labelled: drawLabelled()
      case .chip(let accented): drawRow(accented: accented)
      case .segment: drawRow(accented: false)
      case .play: glyph.draw(center: NSPoint(x: core.midX, y: core.midY), size: iconSize * grow, color: t.ink, alpha: 1)
      }
    }
    func pass(_ colour: NSColor, _ blur: CGFloat, _ drop: CGFloat) {
      ctx.saveGState()
      ctx.setShadow(offset: CGSize(width: 0, height: -drop), blur: blur, color: colour.cgColor)
      ctx.beginTransparencyLayer(auxiliaryInfo: nil)
      withSwap(face)
      ctx.endTransparencyLayer()
      ctx.restoreGState()
    }
    ctx.saveGState()
    ctx.translateBy(x: 0, y: -t.down)
    let k = max(0.6, iconSize / 23)
    if t.heat > 0.03 { pass(t.glow.withAlphaComponent(CGFloat(t.heat) * 0.7), k * (1 + 9 * CGFloat(t.heat)), 0) }
    if t.shade > 0.03, !t.pale { pass(NSColor(white: 0, alpha: 0.9 * CGFloat(t.shade)), 5 * k * CGFloat(t.shade), 0) }
    if t.pale { pass(NSColor(white: 1, alpha: 0.3), 0.5 * k, k) } else { pass(NSColor(white: 0, alpha: 0.9), 2.5 * k, k) }
    ctx.restoreGState()
  }

  private var roundedCore: NSBezierPath {
    let r = min(cornerRadius, core.height / 2)
    return NSBezierPath(roundedRect: core.insetBy(dx: 0.5, dy: 0.5), xRadius: r, yRadius: r)
  }

  /// Box (when there is one), the colours of a button that is on, and the shade under the mouse.
  private func drawBackground(_ path: NSBezierPath, boxed: Bool) {
    if boxed {
      if let tint = skin.tint {
        NSGradient(colors: [skin.palette.light.withAlphaComponent(tint), skin.palette.deep.withAlphaComponent(tint)])?.draw(in: path, angle: -45)
        if ISABarPalette.luminance(skin.ink) < 0.5 { skin.fill.setFill(); path.fill() }
      } else {
        skin.fill.setFill()
        path.fill()
      }
    }
    if let lit = skin.lit, onAmount > 0.01 {
      NSGradient(colors: lit.map { $0.withAlphaComponent(0.9 * onAmount) })?.draw(in: path, angle: -45)
    }
    highlight.setFill()
    path.fill()
    if boxed, skin.edge.alphaComponent > 0 {
      skin.edge.withAlphaComponent(min(1, skin.edge.alphaComponent + 0.16 * hoverAmount)).setStroke()
      path.lineWidth = skin.line
      path.stroke()
    }
  }

  private func drawIconBackground() {
    let d = min(core.width, core.height) - (skin.boxed ? 1 : 0)
    drawBackground(NSBezierPath(ovalIn: NSRect(x: core.midX - d / 2, y: core.midY - d / 2, width: d, height: d)), boxed: skin.boxed)
  }

  private func drawIcon() {
    if let text { drawText(text, at: NSPoint(x: core.midX, y: core.midY), size: fontSize * grow, weight: .semibold) }
    else { drawGlyph(at: NSPoint(x: core.midX, y: core.midY), size: iconSize * grow) }
  }

  private func drawGlyph(at p: NSPoint, size: CGFloat) {
    (shown?.glyph ?? glyph).draw(center: p, size: size, color: iconInk, alpha: alpha, line: skin.iconLine, turn: turned)
  }

  private func drawText(_ s: String, at c: NSPoint, size: CGFloat, weight: NSFont.Weight, color: NSColor? = nil) {
    let font = font(size, weight, digits: true)
    let t = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: onLit(color ?? skin.ink).withAlphaComponent(alpha)])
    let w = t.size().width
    t.draw(at: NSPoint(x: c.x - w / 2, y: c.y - font.capHeight / 2 + font.descender))
  }

  private func drawLabelled() {
    // Icon, 5 pt gap and the label, centred together (label 11.5 pt at an icon of 26).
    var labelFont = font(fontSize, .medium)
    let wide = ((shown?.label ?? label) as NSString).size(withAttributes: [.font: labelFont]).width
    if wide > core.width - 4 { labelFont = font(fontSize * max(0.7, (core.width - 4) / wide), .medium) }
    let line = ceil(labelFont.ascender - labelFont.descender)
    let gap = iconSize * 5 / 26
    let total = iconSize + gap + line
    let top = core.midY + total / 2
    let iconCentre = NSPoint(x: core.midX, y: top - iconSize / 2)
    if let text { drawText(text, at: iconCentre, size: iconSize * 0.66, weight: .semibold) }
    else { drawGlyph(at: iconCentre, size: iconSize * grow) }
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    style.lineBreakMode = .byTruncatingTail
    let t = NSAttributedString(string: shown?.label ?? label, attributes: [.font: labelFont, .paragraphStyle: style,
                                                           .foregroundColor: onLit(skin.softInk).withAlphaComponent(alpha)])
    t.draw(in: NSRect(x: core.minX, y: top - total, width: core.width, height: line))
  }

  private func drawSegmentBackground() {
    guard skin.boxed || hoverAmount + onAmount + pressAmount > 0.01 else { return }
    let r = core.insetBy(dx: 2, dy: 4 * core.height / 50), c = min(cornerRadius, r.height / 2)
    drawBackground(NSBezierPath(roundedRect: r, xRadius: c, yRadius: c), boxed: skin.boxed)
  }

  /// Icon, name and value in one centred row. When it is too long for the box, the row first
  /// shrinks a little, then leaves the name out (the icon says it), then shortens the value.
  private func drawRow(accented: Bool) {
    let room = rowRoom
    let pieces = { [self] in self.rowPieces($0, name: $1, accented: accented) }
    var k = rowScale
    var p = pieces(k, showsName)
    if p.width > room { k = max(value == nil ? 0.66 : Self.smallestRow, k * room / p.width); p = pieces(k, showsName) }
    if p.width > room + 0.5 { k = 1; p = pieces(1, false) }
    let width = min(p.width, room)
    var x = core.midX - width / 2
    let icon = iconSize * k
    drawGlyph(at: NSPoint(x: x + icon / 2, y: core.midY), size: icon * (1 - 0.06 * pressAmount))
    x += icon
    let capHeight = font(fontSize * k, .regular).capHeight
    for t in [p.key, p.value].compactMap({ $0 }) where t.length > 0 {
      x += p.gap
      let font = t.attribute(.font, at: 0, effectiveRange: nil) as! NSFont
      let size = t.size()
      let left = core.midX + width / 2 - x
      let y = core.midY - capHeight / 2 + font.descender
      if size.width <= left + 0.5 {
        t.draw(at: NSPoint(x: x, y: y))
      } else {
        let cut = NSMutableAttributedString(attributedString: t)
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        cut.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: cut.length))
        cut.draw(in: NSRect(x: x, y: y, width: max(0, left), height: ceil(size.height)))
      }
      x += size.width
    }
  }

  private var rowRoom: CGFloat { core.width - 2 * iconSize * 12 / 23 }
  private static let smallestRow: CGFloat = 0.84
  /// How much the row with its name must shrink to fit its box (1: not at all), nil when it can't.
  /// ISABarFace gives a whole group the same answer, so their text keeps one size.
  var rowFit: CGFloat? {
    guard value != nil else { return 1 }
    var k: CGFloat = 1
    while k >= Self.smallestRow {
      if rowPieces(k, name: true, accented: false).width <= rowRoom { return k }
      k -= 0.02
    }
    return nil
  }
  var showsName = true { didSet { if showsName != oldValue { needsDisplay = true } } }
  var rowScale: CGFloat = 1 { didSet { if rowScale != oldValue { needsDisplay = true } } }

  private func rowPieces(_ k: CGFloat, name: Bool, accented: Bool) -> (key: NSAttributedString?, value: NSAttributedString?, gap: CGFloat, width: CGFloat) {
    let gap = iconSize * 10 / 23 * k
    let soft = onLit(value == nil ? skin.ink : skin.softInk)
    let key = name || value == nil ? NSAttributedString(string: shown?.label ?? label, attributes: [
      .font: font(fontSize * k, accented || value == nil ? .semibold : .regular),
      .foregroundColor: soft.withAlphaComponent(alpha)]) : nil
    let v = value.map { NSAttributedString(string: $0, attributes: [
      .font: font(fontSize * k, .semibold, digits: true),
      .foregroundColor: onLit(skin.ink).withAlphaComponent(alpha)]) }
    let w = iconSize * k + (key.map { gap + $0.size().width } ?? 0) + (v.map { gap + $0.size().width } ?? 0)
    return (key, v, gap, w)
  }

  private func drawPlay() {
    let p = skin.palette
    // 0…1 while the wave runs.
    let t = wave.map { min(1, CGFloat((CACurrentMediaTime() - $0.start) / Self.waveTime)) }
    let swell = t.map { sin(.pi * min(1, $0 * 1.25)) } ?? 0
    let d = core.width * (1 + 0.04 * hoverAmount - 0.05 * pressAmount + 0.05 * swell)
    let rect = NSRect(x: bounds.midX - d / 2, y: bounds.midY - d / 2, width: d, height: d)
    let disc = NSBezierPath(ovalIn: rect)
    if skin.glowRadius > 0.5, skin.glowAlpha > 0.01 {
      NSGraphicsContext.saveGraphicsState()
      let glow = NSShadow()
      glow.shadowColor = p.mid.withAlphaComponent(min(1, skin.glowAlpha * (1 + 0.35 * hoverAmount + 0.9 * swell)))
      glow.shadowBlurRadius = skin.glowRadius
      glow.shadowOffset = .zero
      glow.set()
      p.mid.setFill()
      disc.fill()
      NSGraphicsContext.restoreGraphicsState()
    }
    NSGraphicsContext.saveGraphicsState()
    disc.addClip()
    if skin.radial {
      let colors = [ISABarPalette.mix(p.light, .white, 0.2), ISABarPalette.mix(p.light, p.mid, 0.65), p.mid, ISABarPalette.mix(p.deep, .black, 0.16)]
      let centre = NSPoint(x: rect.minX + d * 0.3, y: rect.maxY - d * 0.2)
      var stops: [CGFloat] = [0, 0.45, 0.75, 1]
      NSGradient(colors: colors, atLocations: &stops, colorSpace: .sRGB)?
        .draw(fromCenter: centre, radius: 0, toCenter: centre, radius: d * 1.2, options: [.drawsAfterEndingLocation])
      // A fine light edge along the top.
      let edge = NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5))
      edge.lineWidth = max(1, d * 0.018)
      let lit = NSBezierPath(rect: NSRect(x: rect.minX, y: rect.midY + d * 0.12, width: d, height: d / 2))
      lit.addClip()
      NSColor(white: 1, alpha: 0.4).setStroke()
      edge.stroke()
    } else {
      NSGradient(starting: p.light, ending: p.deep)?.draw(in: rect, angle: -45)
    }
    NSGraphicsContext.restoreGraphicsState()
    if hoverAmount > 0.01 { NSColor(white: 1, alpha: 0.1 * hoverAmount).setFill(); disc.fill() }
    let centre = NSPoint(x: bounds.midX, y: bounds.midY), size = iconSize * grow
    guard let t, let old = wave?.from else {
      glyph.draw(center: centre, size: size, color: p.onAccent, alpha: 1)
      return
    }
    drawWave(t, in: disc, centre: centre, d: d)
    // The old icon shrinks away, the new one springs in.
    let out = min(1, t / 0.28)
    if out < 1 { old.draw(center: centre, size: size * (1 - 0.6 * out), color: p.onAccent, alpha: 1 - out) }
    let into = max(0, (t - 0.1) / 0.9)
    if into > 0 {
      let spring = 1 - exp(-7 * into) * cos(11 * into)
      glyph.draw(center: centre, size: max(1, size * (0.35 + 0.65 * spring)), color: p.onAccent, alpha: min(1, into / 0.18))
    }
  }

  /// A ring of light from the middle to the edge, a flash that fades, and a fine ring leaving the disc.
  private func drawWave(_ t: CGFloat, in disc: NSBezierPath, centre: NSPoint, d: CGFloat) {
    let fade = 1 - t, ease = 1 - fade * fade
    NSGraphicsContext.saveGraphicsState()
    disc.addClip()
    let white = { (a: CGFloat) in NSColor(white: 1, alpha: max(0, a)) }
    NSGradient(starting: white(0.45 * fade * fade), ending: white(0))?.draw(fromCenter: centre, radius: 0, toCenter: centre, radius: d * 0.5, options: [])
    let r = d * 0.62 * ease, band = d * 0.17
    var stops: [CGFloat] = [0, 0.5, 1]
    NSGradient(colors: [white(0), white(0.7 * fade), white(0)], atLocations: &stops, colorSpace: .sRGB)?
      .draw(fromCenter: centre, radius: max(0, r - band), toCenter: centre, radius: r + band, options: [])
    NSGraphicsContext.restoreGraphicsState()
    let reach = d / 2 + max(0, min(bleed - 2, d * 0.22)) * ease
    let ring = NSBezierPath(ovalIn: NSRect(x: centre.x - reach, y: centre.y - reach, width: 2 * reach, height: 2 * reach))
    ring.lineWidth = max(1, d * 0.03 * fade)
    skin.palette.light.withAlphaComponent(0.8 * fade).setStroke()
    ring.stroke()
  }
}

// MARK: - Plain shapes behind the buttons

/// A rounded, edged colour: the volume box, the capsules, the filled badges and the dividers.
final class ISABarSurface: NSView {
  override init(frame: NSRect) { super.init(frame: frame); wantsLayer = true }
  required init?(coder: NSCoder) { fatalError() }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  func set(fill: NSColor, edge: NSColor? = nil, radius: CGFloat, line: CGFloat = 1) {
    layer?.backgroundColor = fill.cgColor
    layer?.borderWidth = edge == nil ? 0 : line
    layer?.borderColor = edge?.cgColor
    layer?.cornerRadius = min(radius, min(bounds.width, bounds.height) / 2)
    layer?.cornerCurve = .continuous
    if let l = layer, l.cornerRadius >= bounds.height / 2 - 0.5 { l.cornerCurve = .circular }
  }
}

/// The floating panel: a translucent gradient with a fine coloured edge and a small glow around it.
final class ISABarPanelView: NSView {
  private let halo = CALayer()
  private let body = CAGradientLayer()
  private let ring = CALayer()
  private let ringLight = CAGradientLayer()
  private let ringMask = CAShapeLayer()
  private var drawn = ""

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.masksToBounds = false
    body.borderWidth = 1
    body.startPoint = CGPoint(x: 0.5, y: 1)
    body.endPoint = CGPoint(x: 0.5, y: 0)
    ringLight.startPoint = CGPoint(x: 0, y: 0.5)
    ringLight.endPoint = CGPoint(x: 1, y: 0.5)
    ringMask.fillColor = nil
    ringMask.strokeColor = NSColor.white.cgColor
    ring.mask = ringMask
    ring.addSublayer(ringLight)
    for l in [halo, body, ring] { layer?.addSublayer(l) }
  }

  required init?(coder: NSCoder) { fatalError() }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// `ringAlpha` / `haloAlpha`: strength of the coloured edge and of the glow around the panel.
  func set(theme: ISABarTheme, palette p: ISABarPalette, background: CGFloat, radius r0: CGFloat, scale s: CGFloat,
           ringAlpha: CGFloat, haloAlpha: CGFloat, moving: Bool) {
    let r = min(r0, bounds.height / 2)
    let contents = window?.backingScaleFactor ?? 2
    let key = "\(bounds.size) \(theme) \(p) \(background) \(r) \(s) \(ringAlpha) \(haloAlpha) \(moving) \(contents)"
    guard key != drawn else { return }
    drawn = key
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    let (top, bottom) = theme.panel(p)
    func strength(_ c: NSColor) -> CGColor { c.withAlphaComponent(min(1, c.alphaComponent * background)).cgColor }
    body.frame = bounds
    body.cornerRadius = r
    body.colors = [strength(top), strength(bottom)]
    body.borderColor = (theme == .light ? NSColor(white: 1, alpha: 0.7) : NSColor(white: 1, alpha: 0.09)).cgColor

    // The coloured edge: light running along a 1.5 pt line.
    let line = max(s < 0.5 ? 0.5 : 1, 1.5 * s)
    body.borderWidth = s < 0.5 ? 0.5 : 1
    ring.frame = bounds
    ring.opacity = Float(min(1, ringAlpha))
    ring.isHidden = ringAlpha < 0.01
    ringMask.frame = bounds
    ringMask.lineWidth = line
    ringMask.path = CGPath(roundedRect: bounds.insetBy(dx: line / 2, dy: line / 2), cornerWidth: max(0, r - line / 2),
                           cornerHeight: max(0, r - line / 2), transform: nil)
    // One pattern is `period` long; the strip holds enough of them to slide by one.
    let period = 1200 * s
    let repeats = Int(ceil(bounds.width / period)) + 1
    var colors: [CGColor] = [], stops: [NSNumber] = []
    let pattern: [(NSColor, CGFloat)] = [(p.light.withAlphaComponent(0.95), 0), (p.mid.withAlphaComponent(0.55), 0.25),
                                         (p.deep.withAlphaComponent(0.85), 0.5), (p.mid.withAlphaComponent(0.55), 0.75)]
    for i in 0..<repeats { for (c, at) in pattern { colors.append(c.cgColor); stops.append(NSNumber(value: (Double(i) + Double(at)) / Double(repeats))) } }
    colors.append(pattern[0].0.cgColor); stops.append(1)
    ringLight.colors = colors
    ringLight.locations = stops
    ringLight.frame = CGRect(x: -period, y: 0, width: period * CGFloat(repeats), height: bounds.height)
    ringLight.removeAnimation(forKey: "flow")
    if moving, ringAlpha >= 0.01 {
      let flow = CABasicAnimation(keyPath: "position.x")
      flow.byValue = period
      flow.duration = 6
      flow.repeatCount = .infinity
      flow.isRemovedOnCompletion = false
      ringLight.add(flow, forKey: "flow")
    } else {
      ringLight.frame.origin.x = 0
      if bounds.width > ringLight.frame.width { ringLight.frame.size.width = bounds.width }
    }

    // Glow and drop shadow, drawn once (at half the sharpness: they are soft) with the panel's own
    // shape left out, so nothing darkens the see-through panel.
    let room = 64 * s
    halo.frame = bounds.insetBy(dx: -room, dy: -room)
    halo.contents = Self.surroundings(size: bounds.size, radius: r, room: room, scale: s, palette: p, glow: haloAlpha,
                                      shadow: theme == .light ? 0.3 : 0.5)
    CATransaction.commit()
  }

  private static func surroundings(size: NSSize, radius: CGFloat, room: CGFloat, scale s: CGFloat, palette p: ISABarPalette,
                                   glow: CGFloat, shadow: CGFloat) -> CGImage? {
    let w = Int(ceil(size.width + 2 * room)), h = Int(ceil(size.height + 2 * room))
    guard w > 0, h > 0, w < 8192, h < 4096,
          let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    let whole = CGRect(x: 0, y: 0, width: w, height: h)
    let panel = CGRect(x: room, y: room, width: size.width, height: size.height)
    let path = CGPath(roundedRect: panel, cornerWidth: radius, cornerHeight: radius, transform: nil)
    c.addRect(whole)
    c.addPath(path)
    c.clip(using: .evenOdd)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -16 * s), blur: 40 * s, color: NSColor(white: 0, alpha: shadow).cgColor)
    c.addPath(path)
    c.setFillColor(NSColor.black.cgColor)
    c.fillPath()
    c.restoreGState()
    if glow > 0.005, let g = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                       space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
      // Only the soft shadow of the shape (the shape itself is drawn far outside), coloured from the accent's light to its deep end.
      let away = CGFloat(w) + 4 * room
      g.setShadow(offset: CGSize(width: away, height: 0), blur: 44 * s, color: NSColor(white: 1, alpha: min(1, glow * 1.1)).cgColor)
      g.addPath(CGPath(roundedRect: panel.offsetBy(dx: -away, dy: 0), cornerWidth: radius, cornerHeight: radius, transform: nil))
      g.setFillColor(NSColor.white.cgColor)
      g.fillPath()
      g.setShadow(offset: .zero, blur: 0, color: nil)
      g.setBlendMode(.sourceIn)
      let colors = [p.light, p.mid, p.deep].compactMap { $0.usingColorSpace(.sRGB)?.cgColor } as CFArray
      if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 0.5, 1]) {
        g.drawLinearGradient(gradient, start: CGPoint(x: panel.minX, y: 0), end: CGPoint(x: panel.maxX, y: 0),
                             options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
      }
      if let image = g.makeImage() { c.draw(image, in: whole) }
    }
    return c.makeImage()
  }
}

// MARK: - Name tag

/// The small tag over a button: its name and its key.
final class ISABarTip: NSView {
  private let text = NSTextField(labelWithString: "")
  private let key = NSTextField(labelWithString: "")
  private let cap = ISABarSurface(frame: .zero)

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.borderWidth = 1
    for v in [text, cap, key] as [NSView] { addSubview(v) }
    text.textColor = .white
    alphaValue = 0
    isHidden = true
  }

  required init?(coder: NSCoder) { fatalError() }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  func show(_ name: String, key keyName: String?, centre x: CGFloat, bottom y: CGFloat, limit: ClosedRange<CGFloat>, scale s: CGFloat,
            palette p: ISABarPalette) {
    layer?.backgroundColor = ISABarPalette.mix(p.deep, ISABarPalette.hex(0x0C0F16), 0.9).withAlphaComponent(0.96).cgColor
    layer?.borderColor = ISABarPalette.mix(p.light, p.mid, 0.4).withAlphaComponent(0.3).cgColor
    layer?.cornerRadius = 9 * s
    text.font = .systemFont(ofSize: 13 * s, weight: .medium)
    text.stringValue = name
    text.sizeToFit()
    let h = round(32 * s), pad = 12 * s
    var w = pad + text.frame.width
    text.setFrameOrigin(NSPoint(x: pad - 2, y: (h - text.frame.height) / 2))
    let hasKey = !(keyName ?? "").isEmpty
    key.isHidden = !hasKey
    cap.isHidden = !hasKey
    if hasKey {
      key.font = .systemFont(ofSize: 11.5 * s, weight: .semibold)
      key.textColor = ISABarPalette.mix(p.light, .white, 0.7)
      key.stringValue = keyName ?? ""
      key.sizeToFit()
      let capW = max(round(23 * s), key.frame.width + 10 * s), capH = round(20 * s)
      cap.frame = NSRect(x: w + 8 * s - 4, y: (h - capH) / 2, width: capW, height: capH)
      cap.set(fill: p.mid.withAlphaComponent(0.18), edge: p.light.withAlphaComponent(0.35), radius: 5 * s)
      key.setFrameOrigin(NSPoint(x: cap.frame.midX - key.frame.width / 2, y: (h - key.frame.height) / 2))
      w = cap.frame.maxX + 10 * s
    } else {
      w += pad - 4
    }
    let left = min(max(x - w / 2, limit.lowerBound), max(limit.lowerBound, limit.upperBound - w))
    frame = NSRect(x: round(left), y: round(y), width: ceil(w), height: h)
    isHidden = false
    NSAnimationContext.runAnimationGroup { $0.duration = 0.12; animator().alphaValue = 1 }
  }

  func hide() {
    guard !isHidden else { return }
    NSAnimationContext.runAnimationGroup({ $0.duration = 0.1; animator().alphaValue = 0 }) { [weak self] in
      if let self, self.alphaValue < 0.01 { self.isHidden = true }
    }
  }
}
