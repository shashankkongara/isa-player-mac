//
//  SettingsBarColor.swift
//  ISA Player
//
//  Settings > Playback Bar > Your own colour: a colour wheel with two linked handles. Dragging the big
//  one picks any colour, and the second colour of the bar follows by the chosen rule (close match, same
//  colour, opposite …). Dragging the small one frees it. Mixes can be kept under "My colours".
//

import Cocoa

/// How the second colour follows the first.
enum ISABarHarmony: String, CaseIterable {
  case close, same, contrast, opposite, free

  var name: String {
    switch self {
    case .close: "Close match"
    case .same: "Lighter shade"
    case .contrast: "Contrast"
    case .opposite: "Opposite"
    case .free: "I choose both"
    }
  }

  func partner(of c: ISABarHSB) -> ISABarHSB? {
    switch self {
    // A lighter neighbour: towards yellow, cyan or magenta, whichever is nearest (the light hues).
    case .close: ISABarHSB(c.h + 0.08 * sin(6 * .pi * c.h), c.s * 0.62, min(1, c.b * 1.12))
    case .same: ISABarHSB(c.h, c.s * 0.42, min(1, c.b * 1.2))
    case .contrast: ISABarHSB(c.h + 1.0 / 3, c.s * 0.85, c.b)
    case .opposite: ISABarHSB(c.h + 0.5, c.s * 0.85, c.b)
    case .free: nil
    }
  }
}

/// Hue, saturation and brightness, each 0…1; the hue goes round.
struct ISABarHSB: Equatable {
  var h: CGFloat, s: CGFloat, b: CGFloat

  init(_ h: CGFloat, _ s: CGFloat, _ b: CGFloat) {
    self.h = h - floor(h)
    self.s = min(1, max(0, s))
    self.b = min(1, max(0, b))
  }

  init(_ c: NSColor) {
    let x = c.usingColorSpace(.sRGB) ?? .white
    let r = x.redComponent, g = x.greenComponent, l = x.blueComponent
    let top = max(r, g, l), d = top - min(r, g, l)
    var hue: CGFloat = 0
    if d > 0.0001 {
      hue = top == r ? (g - l) / d : top == g ? 2 + (l - r) / d : 4 + (r - g) / d
    }
    self.init(hue / 6, top > 0 ? d / top : 0, top)
  }

  var rgb: (CGFloat, CGFloat, CGFloat) {
    func f(_ n: CGFloat) -> CGFloat {
      let k = (n + h * 6).truncatingRemainder(dividingBy: 6)
      return b - b * s * max(0, min(k, 4 - k, 1))
    }
    return (f(5), f(3), f(1))
  }
  var color: NSColor { let (r, g, l) = rgb; return NSColor(srgbRed: r, green: g, blue: l, alpha: 1) }
}

// MARK: - Wheel

final class ISABarWheel: NSView {
  /// The main colour (the deep end of the bar) and its partner (the light end).
  private(set) var main = ISABarHSB(0.6, 0.8, 1)
  private(set) var partner = ISABarHSB(0.5, 0.5, 1)
  /// A handle was dragged: which one, and where to.
  var changed: ((_ movedMain: Bool, ISABarHSB) -> Void)?
  private enum Handle { case main, partner }
  private(set) var isDragging = false
  private var held: Handle?
  private static var disc: CGImage?

  override init(frame: NSRect) {
    super.init(frame: frame)
    setAccessibilityElement(true)
    setAccessibilityRole(.colorWell)
    setAccessibilityLabel("Colour wheel")
    setAccessibilityHelp("Arrow keys: left and right change the colour, up and down its strength")
  }
  required init?(coder: NSCoder) { fatalError() }

  func show(main m: ISABarHSB, partner p: ISABarHSB) {
    guard m != main || p != partner else { return }
    // A grey has no hue of its own: the handle stays on the side where it was.
    main = m.s < 0.005 ? ISABarHSB(main.h, 0, m.b) : m
    partner = p.s < 0.005 ? ISABarHSB(partner.h, 0, p.b) : p
    setAccessibilityValue("#" + ISABarPalette.hexString(main.color))
    needsDisplay = true
  }

  private var radius: CGFloat { min(bounds.width, bounds.height) / 2 - 10 }
  private func point(_ c: ISABarHSB) -> NSPoint {
    let a = c.h * 2 * .pi
    return NSPoint(x: bounds.midX + cos(a) * c.s * radius, y: bounds.midY + sin(a) * c.s * radius)
  }

  /// Every hue around, full colour at the edge to white in the middle. Drawn once.
  private static func makeDisc() -> CGImage? {
    let n = 480
    var px = [UInt8](repeating: 0, count: n * n * 4)
    let mid = CGFloat(n) / 2
    for y in 0..<n {
      for x in 0..<n {
        let dx = CGFloat(x) + 0.5 - mid, dy = mid - CGFloat(y) - 0.5
        let d = hypot(dx, dy)
        let cover = min(1, max(0, mid - d))
        guard cover > 0 else { continue }
        let (r, g, b) = ISABarHSB(atan2(dy, dx) / (2 * .pi), d / (mid - 1), 1).rgb
        let i = (y * n + x) * 4
        px[i] = UInt8(r * cover * 255); px[i + 1] = UInt8(g * cover * 255); px[i + 2] = UInt8(b * cover * 255); px[i + 3] = UInt8(cover * 255)
      }
    }
    return px.withUnsafeMutableBytes { p in
      CGContext(data: p.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
    }
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let c = NSGraphicsContext.current?.cgContext else { return }
    if Self.disc == nil { Self.disc = Self.makeDisc() }
    let r = NSRect(x: bounds.midX - radius, y: bounds.midY - radius, width: radius * 2, height: radius * 2)
    if let disc = Self.disc { c.interpolationQuality = .high; c.draw(disc, in: r) }
    // The wheel darkens with the brightness, so it shows the colours as they will be.
    c.setFillColor(CGColor(gray: 0, alpha: (1 - main.b) * 0.9))
    c.fillEllipse(in: r)
    let a = point(main), b = point(partner)
    for (width, color) in [(CGFloat(3), CGColor(gray: 0, alpha: 0.35)), (1.5, CGColor(gray: 1, alpha: 0.9))] {
      c.setLineWidth(width); c.setStrokeColor(color)
      c.move(to: a); c.addLine(to: b); c.strokePath()
    }
    knob(c, b, 8, partner.color)
    knob(c, a, 12, main.color)
    if window?.firstResponder === self, window?.isKeyWindow == true {
      c.setStrokeColor(NSColor.keyboardFocusIndicatorColor.cgColor); c.setLineWidth(3)
      c.strokeEllipse(in: r.insetBy(dx: -3, dy: -3))
    }
  }

  private func knob(_ c: CGContext, _ p: NSPoint, _ r: CGFloat, _ color: NSColor) {
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -1), blur: 4, color: CGColor(gray: 0, alpha: 0.6))
    c.setFillColor(.white)
    c.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
    c.restoreGState()
    c.setFillColor(color.cgColor)
    c.fillEllipse(in: CGRect(x: p.x - r + 2.5, y: p.y - r + 2.5, width: 2 * r - 5, height: 2 * r - 5))
  }

  override var acceptsFirstResponder: Bool { true }
  override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
  override func resignFirstResponder() -> Bool { needsDisplay = true; return true }
  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    let p = convert(event.locationInWindow, from: nil)
    guard hypot(p.x - bounds.midX, p.y - bounds.midY) < radius + 12 else { return }
    window?.makeFirstResponder(self)
    press(at: p)
  }
  override func mouseDragged(with event: NSEvent) { move(to: convert(event.locationInWindow, from: nil)) }
  override func mouseUp(with event: NSEvent) { release() }

  private func press(at p: NSPoint) {
    let q = point(partner), m = point(main)
    let onPartner = hypot(p.x - q.x, p.y - q.y) < 12, onMain = hypot(p.x - m.x, p.y - m.y) < 14
    held = onPartner && !onMain ? .partner : .main
    isDragging = true
    // Pressing a handle doesn't move it; anywhere else it jumps to the pointer.
    if !onPartner && !onMain { move(to: p) }
  }

  private func move(to p: NSPoint) {
    guard let held else { return }
    let dx = p.x - bounds.midX, dy = p.y - bounds.midY
    let old = held == .main ? main : partner
    let s = min(1, hypot(dx, dy) / radius)
    let hue = s < 0.01 ? old.h : atan2(dy, dx) / (2 * .pi)
    changed?(held == .main, ISABarHSB(hue, s, old.b))
  }

  private func release() { held = nil; isDragging = false }

  override func keyDown(with event: NSEvent) {
    switch event.keyCode {
    case 123: changed?(true, ISABarHSB(main.h + 0.01, main.s, main.b))
    case 124: changed?(true, ISABarHSB(main.h - 0.01, main.s, main.b))
    case 126: changed?(true, ISABarHSB(main.h, main.s + 0.03, main.b))
    case 125: changed?(true, ISABarHSB(main.h, main.s - 0.03, main.b))
    default: super.keyDown(with: event)
    }
  }
}

// MARK: - The whole colour mixer

final class ISABarMixer: NSView {
  private let design: ISABarLayout
  private let wheel = ISABarWheel(frame: .zero)
  private let strip = Strip()
  private let rule = ISABarActionPopUp()
  private let brightness = ISABarActionSlider(value: 1, minValue: 0.35, maxValue: 1, target: nil, action: nil)
  private let first = ISABarHexField(), second = ISABarHexField()
  private let mine = NSStackView()
  private var sampler: NSColorSampler?
  private var keep: ISABarActionButton!

  init(design: ISABarLayout) {
    self.design = design
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false

    rule.controlSize = .small
    rule.font = .systemFont(ofSize: 12)
    rule.addItems(withTitles: ISABarHarmony.allCases.map(\.name))
    rule.setAccessibilityLabel("Second colour")
    rule.changed = { [weak self] i in
      guard let self else { return }
      let mode = ISABarHarmony.allCases[i]
      self.apply(main: self.wheel.main, partner: mode.partner(of: self.wheel.main) ?? self.wheel.partner, mode: mode)
    }
    brightness.controlSize = .small
    brightness.isContinuous = true
    brightness.setAccessibilityLabel("Brightness")
    brightness.changed = { [weak self] v in
      guard let self else { return }
      let m = ISABarHSB(self.wheel.main.h, self.wheel.main.s, v)
      self.follow(m, else: ISABarHSB(self.wheel.partner.h, self.wheel.partner.s, v))
    }
    wheel.changed = { [weak self] isMain, c in
      guard let self else { return }
      if isMain { self.follow(c, else: self.wheel.partner) } else { self.apply(main: self.wheel.main, partner: c, mode: .free) }
    }
    first.setAccessibilityLabel("Main colour code")
    second.setAccessibilityLabel("Second colour code")
    first.entered = { [weak self] c in self.map { $0.follow(ISABarHSB(c), else: $0.wheel.partner) } }
    second.entered = { [weak self] c in self.map { $0.apply(main: $0.wheel.main, partner: ISABarHSB(c), mode: .free) } }

    func button(_ title: String, _ symbol: String, _ tip: String, _ act: @escaping () -> Void) -> ISABarActionButton {
      let b = ISABarActionButton(title: title, target: nil, action: nil)
      b.image = .sf(symbol, withConfiguration: .init(pointSize: 11, weight: .medium))
      b.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
      b.bezelStyle = .rounded
      b.controlSize = .small
      b.font = .systemFont(ofSize: 11)
      b.toolTip = tip
      b.setAccessibilityLabel(tip)
      b.changed = act
      return b
    }
    let pick = button("Pick from the screen", "eyedropper", "Take a colour from anything on the screen") { [weak self] in self?.sample() }
    let swap = button("Swap", "arrow.left.arrow.right", "Swap the two colours") { [weak self] in
      guard let self else { return }
      self.apply(main: self.wheel.partner, partner: self.wheel.main, mode: .free)
    }
    keep = button("Keep", "plus", "Keep this mix under My colours") { [weak self] in
      guard let self else { return }
      ISABarMyColors.add(ISABarPalette.hexString(self.wheel.partner.color), ISABarPalette.hexString(self.wheel.main.color))
      self.fillMine()
      self.showKeep()
    }
    mine.spacing = 2

    func line(_ title: String, _ views: [NSView]) -> NSView {
      let t = NSTextField(labelWithString: title)
      t.font = .systemFont(ofSize: 12)
      t.textColor = .secondaryLabelColor
      t.widthAnchor.constraint(equalToConstant: 92).isActive = true
      let s = NSStackView(views: [t] + views)
      s.spacing = 8
      return s
    }
    let column = NSStackView(views: [
      strip,
      line("Second colour", [rule]),
      line("Brightness", [brightness]),
      line("Codes", [first, second, swap]),
      line("My colours", [mine, keep, pick]),
    ])
    column.orientation = .vertical
    column.alignment = .leading
    column.spacing = 9
    for v in [wheel, column] as [NSView] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
    strip.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      heightAnchor.constraint(equalToConstant: 186),
      wheel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: -8), wheel.centerYAnchor.constraint(equalTo: centerYAnchor),
      wheel.widthAnchor.constraint(equalToConstant: 178), wheel.heightAnchor.constraint(equalToConstant: 178),
      column.leadingAnchor.constraint(equalTo: wheel.trailingAnchor, constant: 18), column.centerYAnchor.constraint(equalTo: centerYAnchor),
      column.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
      strip.heightAnchor.constraint(equalToConstant: 14), strip.widthAnchor.constraint(equalToConstant: 300),
      brightness.widthAnchor.constraint(equalToConstant: 170),
    ])
    fillMine()
  }

  required init?(coder: NSCoder) { fatalError() }

  /// The wheel follows the colours in use, so a mix can start from any of the ready-made ones.
  func show(_ style: ISABarStyle) {
    let p = style.palette(for: design)
    // While dragging, the exact position stays (the saved codes are rounded).
    if !wheel.isDragging { wheel.show(main: near(wheel.main, p.deep), partner: near(wheel.partner, p.light)) }
    if abs(brightness.doubleValue - Double(wheel.main.b)) > 0.004 { brightness.doubleValue = Double(wheel.main.b) }
    strip.palette = p
    let mode = style.accent == "custom" ? ISABarHarmony(rawValue: style.customRule) ?? .free : .close
    rule.selectItem(at: ISABarHarmony.allCases.firstIndex(of: mode) ?? 0)
    first.show(p.deep)
    second.show(p.light)
    showKeep()
    mine.arrangedSubviews.compactMap { $0 as? ISABarSwatch }.forEach { $0.isChosen = style.accent == "custom" && $0.id == style.customStart + style.customEnd }
  }

  /// Keeps the finer position when the saved colour is the same one, only rounded.
  private func near(_ old: ISABarHSB, _ c: NSColor) -> ISABarHSB {
    ISABarPalette.hexString(old.color) == ISABarPalette.hexString(c) ? old : ISABarHSB(c)
  }

  private func showKeep() {
    let pair = (ISABarPalette.hexString(wheel.partner.color), ISABarPalette.hexString(wheel.main.color))
    keep.isEnabled = !ISABarMyColors.all.contains { $0 == pair }
  }

  /// The main colour changed: the second one follows the rule, or stays when there is none.
  private func follow(_ m: ISABarHSB, else other: ISABarHSB) {
    let mode = ISABarHarmony.allCases[max(0, rule.indexOfSelectedItem)]
    apply(main: m, partner: mode.partner(of: m) ?? other, mode: mode)
  }

  private func apply(main m: ISABarHSB, partner p: ISABarHSB, mode: ISABarHarmony) {
    wheel.show(main: m, partner: p)
    ISABarDesign.edit(design) {
      $0.accent = "custom"
      $0.customRule = mode.rawValue
      $0.customStart = ISABarPalette.hexString(p.color)
      $0.customEnd = ISABarPalette.hexString(m.color)
    }
  }

  private func sample() {
    let s = NSColorSampler()
    sampler = s
    s.show { [weak self] c in
      self?.sampler = nil
      if let self, let c { self.follow(ISABarHSB(c), else: self.wheel.partner) }
    }
  }

  private func fillMine() {
    mine.arrangedSubviews.forEach { $0.removeFromSuperview() }
    for (a, b) in ISABarMyColors.all {
      guard let x = ISABarPalette.hex(a), let y = ISABarPalette.hex(b) else { continue }
      let s = ISABarSwatch(id: a + b, name: "Right-click to remove", palette: .custom(x, y), size: 24)
      s.target = self
      s.action = #selector(pickMine(_:))
      let m = NSMenu()
      m.addItem(ISABarMenuItem(title: "Remove from My Colours") { [weak self] in
        ISABarMyColors.remove(a, b)
        self?.fillMine()
        self?.showKeep()
      })
      s.menu = m
      mine.addArrangedSubview(s)
    }
    mine.isHidden = mine.arrangedSubviews.isEmpty
  }

  @objc private func pickMine(_ s: ISABarSwatch) {
    ISABarDesign.edit(design) {
      $0.accent = "custom"
      $0.customRule = ISABarHarmony.free.rawValue
      $0.customStart = String(s.id.prefix(6))
      $0.customEnd = String(s.id.suffix(6))
    }
  }

  /// Tests: drag the big (or small) handle to a hue and saturation through the mouse path.
  func simulateDrag(main: Bool, hue: CGFloat, saturation: CGFloat) {
    let r = min(wheel.bounds.width, wheel.bounds.height) / 2 - 10
    func at(_ h: CGFloat, _ s: CGFloat) -> NSPoint {
      NSPoint(x: wheel.bounds.midX + cos(h * 2 * .pi) * s * r, y: wheel.bounds.midY + sin(h * 2 * .pi) * s * r)
    }
    let from = main ? wheel.main : wheel.partner
    wheel.scrollToVisible(wheel.bounds)
    window?.simulateDrag(from: wheel.convert(at(from.h, from.s), to: nil), to: wheel.convert(at(hue, saturation), to: nil))
  }

  /// The resulting seek bar colours.
  private final class Strip: NSView {
    var palette = ISABarPalette.brightBlue { didSet { if palette != oldValue { needsDisplay = true } } }
    override func draw(_ dirtyRect: NSRect) {
      let p = NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2)
      NSGradient(colors: [palette.light, palette.mid, palette.deep], atLocations: [0, palette.midAt, 1], colorSpace: .sRGB)?.draw(in: p, angle: 0)
    }
  }
}

/// Mixes kept by the user, newest last.
enum ISABarMyColors {
  private static let key = "isaBarMyColours", limit = 8
  static var all: [(String, String)] {
    (UserDefaults.standard.stringArray(forKey: key) ?? []).compactMap {
      $0.count == 12 ? (String($0.prefix(6)), String($0.suffix(6))) : nil
    }
  }
  static func add(_ a: String, _ b: String) {
    let kept = all.map { $0.0 + $0.1 }.filter { $0 != a + b } + [a + b]
    UserDefaults.standard.set(Array(kept.suffix(limit)), forKey: key)
  }
  static func remove(_ a: String, _ b: String) {
    UserDefaults.standard.set(all.map { $0.0 + $0.1 }.filter { $0 != a + b }, forKey: key)
  }
}

/// A colour code like #4B6BFF that can be typed or pasted.
final class ISABarHexField: NSTextField, NSTextFieldDelegate {
  var entered: ((NSColor) -> Void)?
  private var shown = ""

  init() {
    super.init(frame: .zero)
    controlSize = .small
    font = .monospacedSystemFont(ofSize: 11, weight: .regular)
    alignment = .center
    delegate = self
    translatesAutoresizingMaskIntoConstraints = false
    widthAnchor.constraint(equalToConstant: 72).isActive = true
  }
  required init?(coder: NSCoder) { fatalError() }

  func show(_ c: NSColor) {
    shown = "#" + ISABarPalette.hexString(c)
    if currentEditor() == nil { stringValue = shown }
  }

  func controlTextDidEndEditing(_ note: Notification) {
    // Something that is no colour goes back to the one in use.
    guard stringValue != shown else { return }
    if let c = ISABarPalette.hex(stringValue) { entered?(c) }
    stringValue = shown
  }
}
