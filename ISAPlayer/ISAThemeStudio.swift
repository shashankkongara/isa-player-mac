//
//  ISAThemeStudio.swift
//  ISA Player
//
//  Settings > Character Themes: choose Ghost Rider, Doom or Iron Man, and change everything about their fire,
//  smoke and button effects. Every change shows on the player's bar and in the picture here at once.
//

import Cocoa
import UniformTypeIdentifiers

// MARK: - Parts

/// Something with a height that depends on its width.
class ISAStudioPart: NSView {
  override var isFlipped: Bool { true }
  func height(_ width: CGFloat) -> CGFloat { 0 }
}

private func studioText(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight = .regular, _ color: NSColor = ISASkin.ink) -> NSAttributedString {
  let p = NSMutableParagraphStyle()
  p.lineBreakMode = .byWordWrapping
  return NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: p])
}

/// A line of text, with another at its right end.
final class ISAStudioLabel: ISAStudioPart {
  enum Style { case title, heading, label, note }
  private let style: Style
  /// The words themselves.
  var left: String { didSet { if left != oldValue { setAccessibilityValue(left); needsDisplay = true } } }
  var right: String { didSet { if right != oldValue { needsDisplay = true } } }

  init(_ s: String, _ style: Style, right: String = "") {
    self.style = style
    left = s
    self.right = right
    super.init(frame: .zero)
    setAccessibilityElement(true)
    setAccessibilityRole(.staticText)
    setAccessibilityValue(s)
  }
  required init?(coder: NSCoder) { fatalError() }

  private var text: NSAttributedString {
    switch style {
    case .title: studioText(left, 17, .bold)
    case .heading: NSAttributedString(string: left.uppercased(), attributes: [.font: NSFont.systemFont(ofSize: 11.5, weight: .semibold), .foregroundColor: ISASkin.soft, .kern: 0.5])
    case .label: studioText(left, 12.5, .regular, ISASkin.soft)
    case .note: studioText(left, 12, .regular, ISASkin.soft)
    }
  }
  override func height(_ width: CGFloat) -> CGFloat {
    switch style {
    case .title: 26
    case .heading: 22
    case .label: 19
    case .note: ceil(text.boundingRect(with: NSSize(width: width, height: 1000), options: .usesLineFragmentOrigin).height) + 6
    }
  }
  override func draw(_ dirtyRect: NSRect) {
    let t = text, r = studioText(right, 12, .regular, ISASkin.faint), rs = r.size()
    if style == .note { t.draw(with: bounds, options: .usesLineFragmentOrigin); return }
    t.draw(in: NSRect(x: 0, y: 2, width: bounds.width - (right.isEmpty ? 0 : rs.width + 8), height: bounds.height))
    r.draw(at: NSPoint(x: bounds.width - rs.width, y: 2 + (t.size().height - rs.height) / 2))
  }
}

final class ISAStudioLine: ISAStudioPart {
  override func height(_ width: CGFloat) -> CGFloat { 17 }
  override func draw(_ dirtyRect: NSRect) { ISASkin.line.setFill(); NSRect(x: 0, y: 8, width: bounds.width, height: 1).fill() }
}

/// Name, value and a thin slider. Arrow keys move it, a double click goes back to the original value.
final class ISAStudioSlider: ISAStudioPart {
  private let name: String, dial: ISAThemeTables.Dial, start: Double, text: (Double) -> String, changed: (Double) -> Void
  var value: Double { didSet { if value != oldValue { needsDisplay = true; setAccessibilityValue(text(value)) } } }
  var isOff = false { didSet { if isOff != oldValue { needsDisplay = true } } }

  init(_ name: String, _ dial: ISAThemeTables.Dial, value: Double, start: Double? = nil, text: @escaping (Double) -> String, changed: @escaping (Double) -> Void) {
    (self.name, self.dial, self.value, self.start, self.text, self.changed) = (name, dial, value, start ?? dial.start, text, changed)
    super.init(frame: .zero)
    toolTip = "Double-click for the original value"
    setAccessibilityElement(true)
    setAccessibilityRole(.slider)
    setAccessibilityLabel(name)
    setAccessibilityValue(text(value))
  }
  required init?(coder: NSCoder) { fatalError() }

  override func height(_ width: CGFloat) -> CGFloat { 44 }
  private let inset: CGFloat = 7
  private var x: CGFloat { inset + (bounds.width - 2 * inset) * CGFloat((value - dial.min) / (dial.max - dial.min)) }

  override func draw(_ dirtyRect: NSRect) {
    let a: CGFloat = isOff ? 0.4 : 1
    studioText(name, 12.5, .regular, ISASkin.ink.withAlphaComponent(a)).draw(at: NSPoint(x: 0, y: 1))
    let v = studioText(text(value), 12, .semibold, ISASkin.accent.withAlphaComponent(a))
    v.draw(at: NSPoint(x: bounds.width - v.size().width, y: 1))
    ISASkin.box(NSRect(x: 0, y: 27, width: bounds.width, height: 3), 1.5, fill: NSColor(white: 1, alpha: 0.13 * a))
    ISASkin.box(NSRect(x: 0, y: 27, width: x, height: 3), 1.5, fill: ISASkin.accent.withAlphaComponent(a))
    let k = NSRect(x: x - 7, y: 21.5, width: 14, height: 14)
    ISABarPalette.mix(ISASkin.card, ISASkin.accent, 0.55).setFill()
    NSBezierPath(ovalIn: k.insetBy(dx: -1.5, dy: -1.5)).fill()
    NSColor(white: isOff ? 0.5 : 1, alpha: 1).setFill()
    NSBezierPath(ovalIn: k).fill()
    if window?.firstResponder === self, NSApp.isFullKeyboardAccessEnabled { ISASkin.box(bounds, 6, fill: nil, edge: ISASkin.chosenEdge) }
  }

  private func set(_ v: Double) {
    var v = min(dial.max, max(dial.min, v))
    if dial.format == "n" || dial.format == "deg" { v = v.rounded() } else {
      let step = (dial.max - dial.min) / 200
      v = dial.min + ((v - dial.min) / step).rounded() * step
      if abs(v - start) < step * 1.6 { v = start }   // the original value is easy to find again
    }
    guard v != value else { return }
    value = v
    changed(v)
  }
  private func follow(_ e: NSEvent) {
    let p = convert(e.locationInWindow, from: nil)
    set(dial.min + Double((p.x - inset) / max(1, bounds.width - 2 * inset)) * (dial.max - dial.min))
  }
  override func mouseDown(with event: NSEvent) {
    window?.makeFirstResponder(self)
    if event.clickCount == 2 { set(start) } else if convert(event.locationInWindow, from: nil).y > 16 { follow(event) }
  }
  override func mouseDragged(with event: NSEvent) { follow(event) }
  override var acceptsFirstResponder: Bool { true }
  override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
  override func resignFirstResponder() -> Bool { needsDisplay = true; return true }
  private func step(_ d: Double) { set(value + d * (dial.format == "n" ? 1 : (dial.max - dial.min) / 40)) }
  override func keyDown(with event: NSEvent) {
    switch event.keyCode {
    case 123, 125: step(-1)
    case 124, 126: step(1)
    default: super.keyDown(with: event)
    }
  }
  override func accessibilityPerformIncrement() -> Bool { step(1); return true }
  override func accessibilityPerformDecrement() -> Bool { step(-1); return true }
}

/// Anything to click: buttons, chips, segments, tiles, rows.
class ISAStudioButton: ISAStudioPart {
  enum Style { case mini, main, chip, segment }
  let title: String
  private let style: Style
  fileprivate let act: () -> Void
  var isOn = false { didSet { if isOn != oldValue { needsDisplay = true }; setAccessibilityValue(isOn ? 1 : 0) } }
  var isEnabled = true { didSet { needsDisplay = true } }
  fileprivate(set) var hot = false { didSet { needsDisplay = true } }
  fileprivate var down = false { didSet { needsDisplay = true } }

  init(_ title: String, _ style: Style = .mini, _ act: @escaping () -> Void) {
    (self.title, self.style, self.act) = (title, style, act)
    super.init(frame: .zero)
    setAccessibilityElement(true)
    setAccessibilityRole(style == .chip || style == .segment ? .radioButton : .button)
    setAccessibilityLabel(title)
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
  }
  required init?(coder: NSCoder) { fatalError() }

  var wanted: CGFloat { ceil(studioText(title, 12, .semibold).size().width) + (style == .main ? 32 : 24) }
  override func height(_ width: CGFloat) -> CGFloat { style == .segment || style == .chip ? 28 : 30 }

  override func draw(_ dirtyRect: NSRect) {
    let a: CGFloat = isEnabled ? 1 : 0.4, r = bounds.insetBy(dx: 0.5, dy: 0.5), radius = style == .chip ? r.height / 2 : style == .segment ? 6 : 8
    var fill = style == .main ? ISASkin.accent : isOn ? ISASkin.chosen : ISASkin.raised
    if hot, isEnabled { fill = ISABarPalette.mix(fill, .white, down ? 0.16 : 0.07) }
    ISASkin.box(r, radius, fill: fill.withAlphaComponent(a), edge: style == .main ? nil : isOn ? ISASkin.chosenEdge : style == .segment ? nil : ISABarPalette.mix(ISASkin.line, .white, 0.07).withAlphaComponent(a))
    let t = NSMutableAttributedString(attributedString: studioText(title, 12, .semibold, (style == .main ? ISASkin.onAccent : ISASkin.ink).withAlphaComponent(a)))
    let p = NSMutableParagraphStyle()
    p.alignment = .center
    p.lineBreakMode = .byTruncatingTail
    t.addAttribute(.paragraphStyle, value: p, range: NSRange(location: 0, length: t.length))
    let h = ceil(t.size().height)
    t.draw(in: NSRect(x: 4, y: (bounds.height - h) / 2, width: bounds.width - 8, height: h))
  }

  override func mouseEntered(with event: NSEvent) { hot = true }
  override func mouseExited(with event: NSEvent) { hot = false }
  override func mouseDown(with event: NSEvent) { if isEnabled { down = true } }
  override func mouseDragged(with event: NSEvent) { down = isEnabled && bounds.contains(convert(event.locationInWindow, from: nil)) }
  override func mouseUp(with event: NSEvent) { if down { down = false; act() } }
  override func accessibilityPerformPress() -> Bool { if isEnabled { act() }; return isEnabled }
}

/// A picture with a name (and a line about it) under it.
final class ISAStudioTile: ISAStudioButton {
  private let about: String?, art: (NSRect) -> Void
  var image: NSImage? { didSet { needsDisplay = true } }
  private let picture: CGFloat

  init(_ title: String, about: String? = nil, picture: CGFloat, art: @escaping (NSRect) -> Void = { _ in }, _ act: @escaping () -> Void) {
    (self.about, self.art, self.picture) = (about, art, picture)
    super.init(title, .mini, act)
    if let about { setAccessibilityHelp(about) }
  }
  required init?(coder: NSCoder) { fatalError() }

  private func text(_ w: CGFloat) -> NSAttributedString {
    let t = NSMutableAttributedString(attributedString: studioText(title, 12, .semibold))
    if let about { t.append(studioText("\n" + about, 11.5, .regular, ISASkin.soft)) }
    return t
  }
  override func height(_ width: CGFloat) -> CGFloat {
    picture + 14 + max(about == nil ? 30 : 46, ceil(text(width).boundingRect(with: NSSize(width: width - 18, height: 200), options: .usesLineFragmentOrigin).height) + 3)
  }
  override func draw(_ dirtyRect: NSRect) {
    let r = bounds.insetBy(dx: 0.75, dy: 0.75)
    ISASkin.box(r, 10, fill: isOn ? ISASkin.chosen : hot ? ISABarPalette.mix(ISASkin.field, .white, 0.05) : ISASkin.field, edge: isOn ? ISASkin.chosenEdge : ISASkin.line, width: isOn ? 1.5 : 1)
    let flush = about != nil, p = flush ? NSRect(x: 1.5, y: 1.5, width: bounds.width - 3, height: picture) : NSRect(x: 6, y: 6, width: bounds.width - 12, height: picture)
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: flush ? NSRect(x: p.minX, y: p.minY, width: p.width, height: p.height + 20) : p, xRadius: flush ? 9 : 7, yRadius: flush ? 9 : 7).addClip()
    NSBezierPath(rect: p).addClip()
    ISABarPalette.hex(0x050506).setFill()
    p.fill()
    art(p)
    image?.draw(in: p, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    NSGraphicsContext.restoreGraphicsState()
    text(bounds.width).draw(with: NSRect(x: 9, y: p.maxY + 6, width: bounds.width - 18, height: bounds.height - p.maxY - 6), options: .usesLineFragmentOrigin)
  }
}

/// A whole theme to choose: its bar as a wide picture, its name, a line about it, and a tick on the one in use.
final class ISAStudioThemeCard: ISAStudioButton {
  private let about: String, tint: () -> ISABarPalette
  var image: NSImage? { didSet { needsDisplay = true } }
  init(_ title: String, about: String, tint: @escaping () -> ISABarPalette, _ act: @escaping () -> Void) {
    (self.about, self.tint) = (about, tint)
    super.init(title, .chip, act)
    setAccessibilityHelp(about)
  }
  required init?(coder: NSCoder) { fatalError() }
  override func height(_ width: CGFloat) -> CGFloat { 142 }
  override func draw(_ dirtyRect: NSRect) {
    let r = bounds.insetBy(dx: 1, dy: 1), colours = tint()
    ISASkin.box(r, 13, fill: isOn ? ISASkin.chosen : hot ? ISABarPalette.mix(ISASkin.card, .white, 0.05) : ISASkin.card, edge: isOn ? colours.mid : hot ? ISABarPalette.mix(ISASkin.line, .white, 0.2) : ISASkin.line, width: isOn ? 2 : 1)
    let p = NSRect(x: 2, y: 2, width: bounds.width - 4, height: 88)
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: NSRect(x: p.minX, y: p.minY, width: p.width, height: p.height + 20), xRadius: 11.5, yRadius: 11.5).addClip()
    NSBezierPath(rect: p).addClip()
    ISABarPalette.hex(0x070708).setFill()
    p.fill()
    if let image {
      let k = max(p.width / image.size.width, p.height / image.size.height), s = NSSize(width: image.size.width * k, height: image.size.height * k)
      image.draw(in: NSRect(x: p.midX - s.width / 2, y: p.midY - s.height / 2, width: s.width, height: s.height), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    } else { Self.plainBar(p, colours) }
    NSGraphicsContext.restoreGraphicsState()
    studioText(title, 13.5, .semibold).draw(at: NSPoint(x: 14, y: 97))
    studioText(about, 11.5, .regular, ISASkin.soft).draw(in: NSRect(x: 14, y: 116, width: bounds.width - 28, height: 16))
    guard isOn else { return }
    let t = NSRect(x: bounds.width - 32, y: 97, width: 18, height: 18), tick = NSBezierPath()
    colours.mid.setFill()
    NSBezierPath(ovalIn: t).fill()
    tick.move(to: NSPoint(x: t.minX + 5, y: t.midY + 0.5)); tick.line(to: NSPoint(x: t.minX + 8, y: t.midY + 3.5)); tick.line(to: NSPoint(x: t.maxX - 5, y: t.midY - 3.5))
    tick.lineWidth = 1.8
    tick.lineCapStyle = .round
    colours.onAccent.setStroke()
    tick.stroke()
  }

  /// The bar without a theme, in the user's own colours.
  private static func plainBar(_ p: NSRect, _ c: ISABarPalette) {
    let x0 = p.minX + 22, w = p.width - 44, y = p.minY + 28
    ISASkin.box(NSRect(x: x0, y: y - 2, width: w, height: 4), 2, fill: NSColor(white: 1, alpha: 0.24))
    let done = NSBezierPath(roundedRect: NSRect(x: x0, y: y - 2, width: w * 0.42, height: 4), xRadius: 2, yRadius: 2)
    NSGradient(starting: c.light, ending: c.deep)?.draw(in: done, angle: 0)
    NSColor.white.setFill()
    NSBezierPath(ovalIn: NSRect(x: x0 + w * 0.42 - 6, y: y - 6, width: 12, height: 12)).fill()
    let my = p.minY + 58
    NSGradient(starting: c.light, ending: c.deep)?.draw(in: NSBezierPath(ovalIn: NSRect(x: p.midX - 16, y: my - 16, width: 32, height: 32)), angle: -45)
    ISAThemeThumbs.playMark(NSPoint(x: p.midX, y: my), 6, c.onAccent)
    for s in [-1.0, 1.0] as [CGFloat] {
      ISASkin.box(NSRect(x: p.midX + s * 46 - 10, y: my - 10, width: 20, height: 20), 10, fill: NSColor(white: 1, alpha: 0.13))
      ISASkin.box(NSRect(x: p.midX + s * 100 - 30, y: my - 11, width: 60, height: 22), 7, fill: NSColor(white: 1, alpha: 0.13))
    }
  }
}

/// Thumbnail, control and its effect.
final class ISAStudioRow: ISAStudioButton {
  var effect = "" { didSet { if effect != oldValue { needsDisplay = true; setAccessibilityHelp(effect) } } }
  var image: NSImage? { didSet { needsDisplay = true } }
  override func height(_ width: CGFloat) -> CGFloat { 48 }
  override func draw(_ dirtyRect: NSRect) {
    ISASkin.box(bounds, 9, fill: isOn ? ISASkin.chosen : hot ? ISABarPalette.mix(ISASkin.raised, .white, 0.05) : ISASkin.raised)
    let p = NSRect(x: 6, y: 7, width: 62, height: 34)
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: p, xRadius: 6, yRadius: 6).addClip()
    ISABarPalette.hex(0x050506).setFill()
    p.fill()
    image?.draw(in: p, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    NSGraphicsContext.restoreGraphicsState()
    let e = studioText(effect, 12, .semibold, ISASkin.accent), s = e.size()
    studioText(title, 12.5, .regular, isOn ? ISASkin.ink : ISASkin.soft).draw(at: NSPoint(x: 78, y: 16))
    e.draw(at: NSPoint(x: bounds.width - s.width - 11, y: 16.5))
  }
}

/// A small drawing of a bar layout.
final class ISAStudioLayout: ISAStudioButton {
  private let layoutShown: ISABarLayout
  init(_ l: ISABarLayout, _ act: @escaping () -> Void) { layoutShown = l; super.init(l.name, .mini, act) }
  required init?(coder: NSCoder) { fatalError() }
  override func height(_ width: CGFloat) -> CGFloat { 64 }
  override func draw(_ dirtyRect: NSRect) {
    ISASkin.box(bounds.insetBy(dx: 0.75, dy: 0.75), 10, fill: hot ? ISABarPalette.mix(ISASkin.field, .white, 0.04) : ISASkin.field, edge: isOn ? ISASkin.chosenEdge : ISASkin.line, width: isOn ? 1.5 : 1)
    studioText(title, 12, .semibold).draw(at: NSPoint(x: 11, y: 8))
    let g = NSColor(white: 1, alpha: 0.26), w = bounds.width
    func bar(_ x: CGFloat, _ y: CGFloat, _ bw: CGFloat, _ h: CGFloat, _ r: CGFloat = 1) { ISASkin.box(NSRect(x: x, y: y, width: bw, height: h), r, fill: g) }
    switch layoutShown {
    case .pill:
      bar(w * 0.17, 31, w * 0.66, 2)
      ISASkin.box(NSRect(x: w * 0.27, y: 38, width: w * 0.46, height: 16), 8, fill: nil, edge: g)
    case .info:
      bar(11, 35, w - 22, 2)
      let n: CGFloat = 6, b = (w - 22 - 4 * (n - 1)) / n
      for i in 0..<6 { bar(11 + CGFloat(i) * (b + 4), 44, b, 9, 2) }
    case .panel:
      ISASkin.box(NSRect(x: w * 0.18, y: 29, width: w * 0.64, height: 27), 5, fill: nil, edge: g)
      bar(w * 0.22, 36, w * 0.56, 2)
    case .capsules:
      bar(11, 33, w - 22, 2)
      bar(11, 42, 12, 12, 6)
      bar(w * 0.4, 42, w * 0.16, 12, 4)
      bar(w * 0.59, 42, w * 0.22, 12, 4)
      bar(w * 0.84, 42, w * 0.16 - 11, 12, 4)
    }
  }
}

final class ISAStudioSwatch: ISAStudioButton {
  private let color: NSColor
  init(_ name: String, _ hex: String, _ act: @escaping () -> Void) { color = ISABarPalette.hex(hex) ?? .white; super.init(name, .chip, act); toolTip = name }
  required init?(coder: NSCoder) { fatalError() }
  override var wanted: CGFloat { 32 }
  override func height(_ width: CGFloat) -> CGFloat { 32 }
  override func draw(_ dirtyRect: NSRect) {
    let r = bounds.insetBy(dx: 3, dy: 3)
    NSGradient(colors: [ISABarPalette.mix(color, .white, 0.8), color, ISABarPalette.mix(color, .black, 0.55)], atLocations: [0, 0.45, 1], colorSpace: .sRGB)?
      .draw(in: NSBezierPath(ovalIn: r), relativeCenterPosition: NSPoint(x: -0.35, y: -0.4))
    if isOn || hot {
      let p = NSBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1))
      p.lineWidth = 2
      NSColor(white: 1, alpha: isOn ? 1 : 0.3).setStroke()
      p.stroke()
    }
  }
}

/// A name with a switch.
final class ISAStudioToggle: ISAStudioPart {
  private let label: ISAStudioLabel
  let knob = ISABarActionSwitch()
  init(_ name: String, _ changed: @escaping (Bool) -> Void) {
    label = ISAStudioLabel(name, .label)
    super.init(frame: .zero)
    addSubview(label)
    addSubview(knob)
    knob.changed = changed
    knob.setAccessibilityLabel(name)
  }
  required init?(coder: NSCoder) { fatalError() }
  override func height(_ width: CGFloat) -> CGFloat { 34 }
  override func layout() {
    super.layout()
    let s = knob.intrinsicContentSize
    knob.frame = NSRect(x: bounds.width - s.width, y: (bounds.height - s.height) / 2, width: s.width, height: s.height)
    label.frame = NSRect(x: 0, y: 7, width: bounds.width - s.width - 8, height: 20)
  }
}

/// Parts side by side: each as wide as it wants, wrapping (`fill`: equal widths in one row or in `columns`).
final class ISAStudioFlow: ISAStudioPart {
  private let parts: [NSView], gap: CGFloat, last: Bool
  var columns: Int?
  init(_ parts: [NSView], columns: Int? = nil, gap: CGFloat = 8, lastAtEnd: Bool = false) {
    (self.parts, self.columns, self.gap, last) = (parts, columns, gap, lastAtEnd)
    super.init(frame: .zero)
    parts.forEach(addSubview)
  }
  required init?(coder: NSCoder) { fatalError() }

  @discardableResult private func place(_ width: CGFloat, _ put: Bool) -> CGFloat {
    var y: CGFloat = 0
    if let n = columns {
      let w = (width - gap * CGFloat(n - 1)) / CGFloat(n)
      for i in stride(from: 0, to: parts.count, by: n) {
        let row = parts[i..<min(parts.count, i + n)], h = row.map { ($0 as? ISAStudioPart)?.height(w) ?? $0.frame.height }.max() ?? 0
        if put { for (j, p) in row.enumerated() { p.frame = NSRect(x: CGFloat(j) * (w + gap), y: y, width: w, height: h) } }
        y += h + gap
      }
      return max(0, y - gap)
    }
    var x: CGFloat = 0, rowH: CGFloat = 0
    for (i, p) in parts.enumerated() {
      let w = min(width, (p as? ISAStudioButton)?.wanted ?? p.frame.width), h = (p as? ISAStudioPart)?.height(w) ?? p.frame.height
      if x > 0, x + w > width { x = 0; y += rowH + gap; rowH = 0 }
      rowH = max(rowH, h)
      if put { p.frame = NSRect(x: last && i == parts.count - 1 ? width - w : x, y: y + (h < rowH ? (rowH - h) / 2 : 0), width: w, height: h) }
      x += w + gap
    }
    return y + rowH
  }
  override func height(_ width: CGFloat) -> CGFloat { place(width, false) }
  override func layout() { super.layout(); place(bounds.width, true) }
}

/// Any view with a fixed height.
final class ISAStudioBox: ISAStudioPart {
  private let view: NSView, tall: CGFloat
  init(_ v: NSView, _ h: CGFloat) { view = v; tall = h; super.init(frame: .zero); addSubview(v) }
  required init?(coder: NSCoder) { fatalError() }
  override func height(_ width: CGFloat) -> CGFloat { tall }
  override func layout() { super.layout(); view.frame = bounds }
}

/// A card: parts under each other.
final class ISAStudioCard: ISAStudioPart {
  private var parts: [(view: ISAStudioPart, gap: CGFloat)] = []
  func set(_ p: [(ISAStudioPart, CGFloat)]) {
    parts.forEach { $0.view.removeFromSuperview() }
    parts = p.map { (view: $0.0, gap: $0.1) }
    parts.forEach { addSubview($0.view) }
    needsLayout = true
  }
  private let pad: CGFloat = 18
  override func height(_ width: CGFloat) -> CGFloat { 2 * pad - 3 + parts.reduce(0) { $0 + $1.gap + $1.view.height(width - 2 * pad) } }
  override func layout() {
    super.layout()
    var y = pad - 3
    for p in parts {
      let w = bounds.width - 2 * pad, h = p.view.height(w)
      y += p.gap
      p.view.frame = NSRect(x: pad, y: y, width: w, height: h)
      y += h
    }
  }
  override func draw(_ dirtyRect: NSRect) {
    let r = bounds.insetBy(dx: 0.5, dy: 0.5)
    NSGradient(starting: ISASkin.card, ending: ISASkin.cardEnd)?.draw(in: NSBezierPath(roundedRect: r, xRadius: 16, yRadius: 16), angle: 90)
    ISASkin.box(r, 16, fill: nil, edge: ISASkin.line)
  }
}

// MARK: - Thumbnails

/// Pictures of the effects, drawn by the theme itself, a few at a time so Settings stays quick.
enum ISAThemeThumbs {
  private static var kept: [String: NSImage] = [:]
  private static var waiting: [(key: String, make: () -> NSImage?, done: [(NSImage) -> Void])] = []
  private static var busy = false

  /// `family`: `.seek`, `.volS`, or any button.
  static func get(_ c: ISACharacter, _ family: ISAThemeKey, _ fx: Int, _ done: @escaping (NSImage) -> Void) {
    let o = ISATheme.options(c), k: ISAThemeKey = family.isButton ? .isa : family, key = "\(c.rawValue) \(k.rawValue) \(fx) \(o.paint)"
    if let i = kept[key] { done(i); return }
    if let n = waiting.firstIndex(where: { $0.key == key }) { waiting[n].done.append(done); return }
    waiting.append((key, { draw(c, k, fx, o) }, [done]))
    guard !busy else { return }
    busy = true
    ISAThemeView.build { ISAThemeView.build(.im) { next() } }
  }

  /// A theme's own bar in small, burning, with the user's colours and flame style: the cards that choose a theme.
  static func bar(_ c: ISACharacter, _ done: @escaping (NSImage) -> Void) {
    let o = ISATheme.options(c), key = "bar \(c.rawValue) \(o.paint) \(["mix", "style", "region", "knob", "inten"].map { "\(o[$0])" })"
    if let i = kept[key] { done(i); return }
    if let n = waiting.firstIndex(where: { $0.key == key }) { waiting[n].done.append(done); return }
    waiting.append((key, {
      let size = CGSize(width: 440, height: 88), w = Double(size.width), m = w / 2, y = 58.0
      var places = [ISAThemePlace?](repeating: nil, count: ISAThemeKey.allCases.count)
      places[ISAThemeKey.seek.index] = ISAThemePlace(kind: 4, x: 22, y: 15, w: w - 44, h: 26)
      places[ISAThemeKey.play.index] = ISAThemePlace(kind: 2, x: m - 19, y: y - 19, w: 38, h: 38)
      for (k, s) in [(ISAThemeKey.back, -1.0), (.fwd, 1)] { places[k.index] = ISAThemePlace(kind: 1, x: m + s * 50 - 15, y: y - 15, w: 30, h: 30) }
      for (k, s) in [(ISAThemeKey.speed, -1.0), (.audio, 1)] { places[k.index] = ISAThemePlace(kind: 0, x: m + s * 116 - 38, y: y - 15, w: 76, h: 30, corner: 8, icon: m + s * 116) }
      guard let art = ISAThemeView.picture(o, size: size, unit: 1, scale: 2, places: places, after: 1.6, { e in
        e.set(position: 0.55, jumps: false)
        e.trigger(.play)
      }) else { return nil }
      return NSImage(size: size, flipped: true) { r in
        art.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        playMark(NSPoint(x: m, y: y), 6.5, NSColor(white: 1, alpha: 0.92))
        for s in [-1.0, 1.0] { ISASkin.box(NSRect(x: m + s * 116 - 17, y: y - 1.5, width: 34, height: 3), 1.5, fill: NSColor(white: 1, alpha: 0.55)) }
        return true
      }
    }, [done]))
    guard !busy else { return }
    busy = true
    ISAThemeView.build { ISAThemeView.build(.im) { next() } }
  }

  static func playMark(_ c: NSPoint, _ r: CGFloat, _ color: NSColor) {
    let p = NSBezierPath()
    p.move(to: NSPoint(x: c.x - r * 0.65, y: c.y - r)); p.line(to: NSPoint(x: c.x + r, y: c.y)); p.line(to: NSPoint(x: c.x - r * 0.65, y: c.y + r)); p.close()
    p.lineJoinStyle = .round
    p.lineWidth = 1.5
    color.setFill(); color.setStroke()
    p.fill(); p.stroke()
  }

  private static func next() {
    guard !waiting.isEmpty else { busy = false; return }
    let w = waiting.removeFirst()
    if let i = w.make() {
      if kept.count > 160 { kept.removeAll() }
      kept[w.key] = i
      w.done.forEach { $0(i) }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.004) { next() }
  }

  private static func draw(_ c: ISACharacter, _ k: ISAThemeKey, _ fx: Int, _ now: ISAThemeOptions) -> NSImage? {
    var o = ISAThemeOptions(c)
    for key in ["sw", "cust", "mix"] where o.v[key] != nil { o[key] = now[key] }
    o.colour = now.colour
    (o.lacquer, o.trim) = (now.lacquer, now.trim)
    if c == .im { for key in ["gloss", "flake", "wear", "detail", "out"] { o[key] = now[key] } }
    var x = o.control(k)
    x.fx = fx
    o.controls[k] = x
    let f = c.effect(k, fx), size = CGSize(width: 112, height: 50), unit: CGFloat = k.isButton ? 0.8 : 0.9
    let w = Double(size.width / unit), h = Double(size.height / unit)
    var places = [ISAThemePlace?](repeating: nil, count: ISAThemeKey.allCases.count)
    places[k.index] = k.isButton ? ISAThemePlace(kind: 0, x: 6, y: (h - 48) / 2 + 2, w: w - 12, h: 48, corner: 11, icon: 30)
      : ISAThemePlace(kind: k == .seek ? 4 : 5, x: 8, y: h / 2 - 8, w: w - 16, h: 26)
    let t = f.still > 0 ? f.still : min(0.62, f.window * 0.42)
    return ISAThemeView.picture(o, size: size, unit: unit, scale: 2, places: places, after: k.isButton ? t : 0.45) { e in
      switch k {
      case .seek: e.set(position: 0.35); e.set(position: 0.78)
      case .volS: e.set(volume: 0.3, shown: true); e.set(volume: 0.72, shown: true)
      default: e.trigger(k, at: (w * 0.36, h * 0.55))
      }
    }
  }
}

// MARK: - The page

final class ISAThemeStudio: NSView {
  override var isFlipped: Bool { true }
  static weak var current: ISAThemeStudio?

  /// The themes to choose from, always at the top.
  private var cards: [ISAStudioThemeCard] = []
  private var row: ISAStudioFlow!
  private let picture = ISABarPicture(layout: ISABarDesign.layout, moving: true)
  private let hint = ISAStudioLabel("Click any control on the bar to fire its effect. Drag the timeline and the volume.", .note)
  private var tools: ISAStudioFlow!
  private var sequenceButton: ISAStudioButton!
  private var motionButton: ISAStudioButton!
  private let look = ISAStudioCard(), saved = ISAStudioCard(), ambient = ISAStudioCard(), controls = ISAStudioCard()
  private var tall: NSLayoutConstraint!
  private var updaters: [(ISAThemeOptions) -> Void] = []
  private var built = ""
  private var fitted: [ISAThemeKey] = []
  private var observers: [NSObjectProtocol] = []
  /// The control being changed; kept while the app runs.
  private static var chosen: [ISACharacter: ISAThemeKey] = [:]
  private static var copied: (from: ISAThemeKey, control: ISAThemeControl)?
  private var sequence: Timer?
  private var preview: Timer?
  private let name = NSTextField()
  private let box = NSTextView()
  private var message = ""

  private var autoPreview: Bool {
    get { UserDefaults.standard.object(forKey: "isaTheme.autoPreview") as? Bool ?? true }
    set { UserDefaults.standard.set(newValue, forKey: "isaTheme.autoPreview") }
  }

  init() {
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    tall = heightAnchor.constraint(equalToConstant: 900)
    tall.isActive = true
    cards = ISACharacter.choices.map { c in
      ISAStudioThemeCard(c?.name ?? "No theme", about: c?.about ?? "Your own bar colours", tint: {
        guard let c, let h = ISABarPalette.hex(ISATheme.options(c).hex) else { return ISABarDesign.palette }
        return ISABarPalette(light: ISABarPalette.mix(h, .white, 0.35), mid: h, deep: ISABarPalette.mix(h, .black, 0.3))
      }) { ISATheme.character = c }
    }
    row = ISAStudioFlow(cards, columns: 4, gap: 14)
    sequenceButton = ISAStudioButton("Play sequence") { [weak self] in self?.toggleSequence() }
    motionButton = ISAStudioButton("Reduce motion") { ISATheme.reduceMotion.toggle() }
    tools = ISAStudioFlow([sequenceButton, motionButton])
    picture.onControl = { [weak self] k in self?.choose(k) }
    for v in [row, picture, hint, tools, look, saved, ambient, controls] as [NSView] { addSubview(v) }
    name.placeholderString = "Name this look"
    name.isBezeled = true
    name.bezelStyle = .roundedBezel
    name.font = .systemFont(ofSize: 12.5)
    box.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
    box.isRichText = false
    box.isAutomaticQuoteSubstitutionEnabled = false
    box.textColor = ISASkin.soft
    box.backgroundColor = ISASkin.field
    box.textContainerInset = NSSize(width: 6, height: 7)
    box.setAccessibilityLabel("Exported settings")
    Self.current = self
    update()
    for n in [Notification.Name.isaThemeChanged, .isaBarDesignChanged] {
      observers.append(NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.update() })
    }
  }
  required init?(coder: NSCoder) { fatalError() }
  deinit { observers.forEach(NotificationCenter.default.removeObserver) }

  override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); if window == nil { sequence?.invalidate(); sequence = nil; sequenceButton.isOn = false } }

  // MARK: Layout

  override func layout() {
    super.layout()
    let w = bounds.width, g: CGFloat = 18
    guard w > 200 else { return }
    // Four themes side by side, or two and two where their names wouldn't fit.
    row.columns = w < 640 ? 2 : 4
    row.frame = NSRect(x: 0, y: 4, width: w, height: row.height(w))
    picture.windowWidth = max(1100, min(1500, w * 1.25))
    picture.frame = NSRect(x: 0, y: row.frame.maxY + 14, width: w, height: min(330, max(190, w * 0.27)))
    // Which controls fit is known once the bar has its size.
    picture.layoutSubtreeIfNeeded()
    let fit = shown.map(\.key)
    if fit != fitted { fitted = fit; DispatchQueue.main.async { [weak self] in self?.update() } }
    var y = picture.frame.maxY + 10
    let toolsWidth = sequenceButton.wanted + motionButton.wanted + 9
    tools.frame = NSRect(x: w - toolsWidth, y: y, width: toolsWidth, height: 30)
    hint.frame = NSRect(x: 2, y: y + 6, width: max(50, w - toolsWidth - 16), height: 20)
    y += ISATheme.character == nil ? 34 : 44
    func put(_ c: ISAStudioCard, _ x: CGFloat, _ y: inout CGFloat, _ cw: CGFloat) {
      let h = c.height(cw)
      c.frame = NSRect(x: x, y: y, width: cw, height: h)
      y += h + g
    }
    let on = ISATheme.character != nil
    for c in [look, saved, ambient, controls] { c.isHidden = !on }
    if !on {} else if w >= 1040 {
      let a = floor((w - 2 * g) * 0.297), b = w - 2 * g - 2 * a
      var y1 = y, y2 = y, y3 = y
      put(look, 0, &y1, a); put(saved, 0, &y1, a); put(ambient, a + g, &y2, a); put(controls, 2 * (a + g), &y3, b)
      y = max(y1, y2, y3)
      // Cards in a row end together.
      saved.frame.size.height = y - g - saved.frame.minY
      ambient.frame.size.height = y - g - ambient.frame.minY
      controls.frame.size.height = y - g - controls.frame.minY
    } else if w >= 660 {
      let a = floor((w - g) * 0.44), b = w - g - a
      var y1 = y, y2 = y
      put(look, 0, &y1, a); put(ambient, 0, &y1, a)
      put(controls, a + g, &y2, b); put(saved, a + g, &y2, b)
      y = max(y1, y2)
    } else { put(look, 0, &y, w); put(controls, 0, &y, w); put(ambient, 0, &y, w); put(saved, 0, &y, w) }
    if abs(tall.constant - y) > 0.5 { let h = y; DispatchQueue.main.async { [weak self] in self?.tall.constant = h } }
  }

  // MARK: Contents

  private func key(_ c: ISACharacter) -> ISAThemeKey {
    let k = Self.chosen[c] ?? .play
    return shown.contains { $0.key == k } ? k : .play
  }
  private var shown: [(key: ISAThemeKey, shape: ISATheme.Shape)] { picture.face.themeControls() }

  private func choose(_ k: ISAThemeKey) {
    guard let c = ISATheme.character, key(c) != k else { return }
    Self.chosen[c] = k
    update()
  }

  private func update() {
    let c = ISATheme.character
    if picture.face.design != ISABarDesign.layout { picture.set(ISABarDesign.layout) } else { picture.refresh() }
    picture.layoutSubtreeIfNeeded()
    for (t, v) in zip(cards, ISACharacter.choices) {
      t.isOn = v == c
      t.needsDisplay = true
      if let v { ISAThemeThumbs.bar(v) { [weak t] in t?.image = $0 } }
    }
    motionButton.isOn = ISATheme.reduceMotion
    motionButton.isHidden = c == nil
    sequenceButton.isHidden = c == nil
    hint.left = c == nil ? "Your own bar. Pick a character above to set it on fire, wrap it in green sorcery or plate it in armour; your colours come back with No theme."
      : "Click any control on the bar to fire its effect. Drag the timeline and the volume."
    guard let c else {
      built = ""
      needsLayout = true
      return
    }
    let o = ISATheme.options(c), k = key(c), x = o.control(k)
    let now = "\(c) \(k) \(x.fx) \(ISABarDesign.layout) \(shown.map(\.key.rawValue)) \(ISATheme.saved.map(\.name)) \(o["idle"]) \(message)"
    if now != built {
      built = now
      updaters = []
      buildLook(c)
      buildSaved(c)
      buildAmbient(c, k)
      buildControls(c, k)
    }
    updaters.forEach { $0(o) }
    needsLayout = true
    for v in [look, saved, ambient, controls] as [NSView] { v.needsDisplay = true }
  }

  private func fire(_ k: ISAThemeKey, soon: Bool = false) {
    preview?.invalidate()
    preview = Timer.scheduledTimer(withTimeInterval: soon ? 0.25 : 0.02, repeats: false) { [weak self] _ in self?.picture.face.previewTheme(k) }
  }

  private func toggleSequence() {
    if let s = sequence { s.invalidate(); sequence = nil; sequenceButton.isOn = false; return }
    var i = 0
    sequenceButton.isOn = true
    sequence = Timer.scheduledTimer(withTimeInterval: 1.3, repeats: true) { [weak self] _ in
      guard let self else { return }
      let all = self.shown.map(\.key)
      guard i < all.count else { self.toggleSequence(); return }
      self.picture.face.previewTheme(all[i])
      i += 1
    }
    sequence?.fire()
  }

  private func segments(_ c: ISACharacter, _ names: [(String, Double)], _ key: String) -> ISAStudioFlow {
    let b = names.map { n, v in ISAStudioButton(n, .segment) { ISATheme.edit(c) { $0[key] = v } } }
    updaters.append { o in
      let now = key == "style" && o[key] == 2 ? 0 : o[key]
      for (b, n) in zip(b, names) { b.isOn = n.1 == now }
    }
    return ISAStudioFlow(b, columns: b.count)
  }

  private func toggle(_ name: String, _ get: @escaping (ISAThemeOptions) -> Bool, _ set: @escaping (Bool) -> Void) -> ISAStudioToggle {
    let t = ISAStudioToggle(name, set)
    updaters.append { t.knob.state = get($0) ? .on : .off }
    return t
  }

  private func buildLook(_ c: ISACharacter) {
    let gr = c == .gr, iron = c == .im
    let layouts = ISABarLayout.allCases.map { l in
      let b = ISAStudioLayout(l) { ISABarDesign.layout = l }
      b.isOn = l == ISABarDesign.layout
      return b
    }
    let presets = c.presets.enumerated().map { i, p in
      ISAStudioTile(p.name, about: p.about, picture: 46, art: { Self.presetArt(c, p, $0) }) { ISATheme.edit(c) { $0.apply(p) } }
    }
    let presetHead = ISAStudioLabel("Preset", .heading), colourHead = ISAStudioLabel(gr ? "Fire colour" : "Energy colour", .heading)
    let swatches = c.swatches.enumerated().map { i, s in ISAStudioSwatch(s.name, s.hex) { ISATheme.edit(c) { $0["sw"] = Double(i); $0["cust"] = 0 } } }
    let well = ISABarActionWell()
    well.setAccessibilityLabel("Own theme colour")
    well.toolTip = "Own colour"
    well.setFrameSize(NSSize(width: 44, height: 22))
    well.translatesAutoresizingMaskIntoConstraints = true
    well.changed = { v in ISATheme.edit(c) { $0.colour = ISABarPalette.hexString(v); $0["cust"] = 1 } }
    updaters.append { o in
      let p = ISATheme.preset(o)
      for (i, t) in presets.enumerated() { t.isOn = i == p }
      presetHead.right = p.map { c.presets[$0].name } ?? "Custom"
      let own = o["cust"] != 0
      for (i, s) in swatches.enumerated() { s.isOn = !own && i == Int(o["sw"]) }
      colourHead.right = own ? "Custom #\(o.colour)" : c.swatches[min(c.swatches.count - 1, Int(o["sw"]))].name
      if ISABarPalette.hexString(well.color) != o.colour, let x = ISABarPalette.hex(o.colour) { well.color = x }
    }
    var p: [(ISAStudioPart, CGFloat)] = [
      (ISAStudioLabel("Look", .title, right: c.about), 0), (ISAStudioLabel("Layout", .heading, right: ISABarDesign.layout.name), 8), (ISAStudioFlow(layouts, columns: 2), 2),
      (presetHead, 14), (ISAStudioFlow(presets, columns: 3), 2), (colourHead, 14), (ISAStudioFlow(swatches + [well], gap: 3), 2)]
    if iron { p += armour(c) }
    p.append((ISAStudioLabel(gr ? "Timeline fire" : iron ? "Reactor and timeline" : "Smoke and surge", .heading), 14))
    if gr {
      p += [(ISAStudioLabel("Flame style", .label), 4), (segments(c, [("Hellfire", 0), ("Smoulder", 1), ("Embers", 3)], "style"), 1),
            (ISAStudioLabel("Bar burns", .label), 8), (segments(c, [("Played part", 0), ("Behind wheel", 1)], "region"), 1),
            (ISAStudioLabel("Timeline knob", .label), 8), (segments(c, [("Wheel", 0), ("Ember", 1)], "knob"), 1)]
    } else if iron {
      p += [(ISAStudioLabel("Timeline knob", .label), 4), (segments(c, [("Repulsor", 0), ("Reactor", 1)], "knob"), 1),
            (ISAStudioLabel("Bar charge", .label), 8), (segments(c, [("Played part", 0), ("Behind knob", 1)], "region"), 1)]
    } else {
      p += [(ISAStudioLabel("Smoke colour", .label), 4), (segments(c, [("Green", 0), ("Green + black", 1), ("Black core", 2)], "mix"), 1),
            (toggle("Smoke surges when a control is pressed", { $0["surge"] != 0 }, { v in ISATheme.edit(c) { $0["surge"] = v ? 1 : 0 } }), 6)]
    }
    p.append((toggle(gr ? "Ambient fire and smoke at rest" : iron ? "Breathing seams and glints at rest" : "Ambient smoke at rest", { $0["idle"] != 0 }, { v in ISATheme.edit(c) { $0["idle"] = v ? 1 : 0 } }), gr || iron ? 6 : 0))
    look.set(p)
  }

  /// Iron Man's lacquer and trim: six of each, or any colour.
  private func armour(_ c: ISACharacter) -> [(ISAStudioPart, CGFloat)] {
    let head = ISAStudioLabel("Armour finish", .heading)
    var parts: [(ISAStudioPart, CGFloat)] = [(head, 14)]
    for (title, list, path) in [("Lacquer", ISAThemeTables.lacquers, \ISAThemeOptions.lacquer), ("Trim", ISAThemeTables.trims, \ISAThemeOptions.trim)] {
      let swatches = list.map { n in ISAStudioSwatch(n.name, n.hex) { ISATheme.edit(c) { $0[keyPath: path] = n.hex } } }
      let well = ISABarActionWell()
      well.setAccessibilityLabel("Own \(title.lowercased()) colour")
      well.toolTip = "Own colour"
      well.setFrameSize(NSSize(width: 44, height: 22))
      well.translatesAutoresizingMaskIntoConstraints = true
      well.changed = { v in ISATheme.edit(c) { $0[keyPath: path] = ISABarPalette.hexString(v) } }
      let label = ISAStudioLabel(title, .label)
      updaters.append { o in
        let now = o[keyPath: path]
        for (s, n) in zip(swatches, list) { s.isOn = n.hex == now }
        label.right = list.first { $0.hex == now }?.name ?? "#\(now)"
        if ISABarPalette.hexString(well.color) != now, let x = ISABarPalette.hex(now) { well.color = x }
      }
      parts += [(label, 4), (ISAStudioFlow(swatches + [well], gap: 3), 2)]
    }
    return parts
  }

  /// A glow in the preset's colour, as tall and as smoky as the preset.
  private static func presetArt(_ c: ISACharacter, _ p: ISAThemeTables.Preset, _ r: NSRect) {
    if c == .im { armourArt(p, r); return }
    let sw = c.swatches[Int(p.values["sw"] ?? 0)].hex, col = ISABarPalette.hex(sw) ?? .orange
    let tall = CGFloat(p.values[c == .gr ? "height" : "plume"] ?? 0.4), wind = CGFloat(p.values["wind"] ?? 0), lots = CGFloat(p.values[c == .gr ? "embers" : "motes"] ?? 1)
    let dark = CGFloat(c == .gr ? p.values["black"] ?? 0 : p.values["mix"] == 2 ? 0.8 : 0)
    guard let g = NSGraphicsContext.current?.cgContext else { return }
    g.saveGState()
    g.translateBy(x: r.midX - wind * r.width * 0.2, y: r.maxY + 3)
    g.scaleBy(x: r.width * 0.55, y: r.height * (0.55 + 0.75 * tall))
    let glow = NSGradient(colorsAndLocations: (ISABarPalette.mix(col, .white, 0.45), 0), (col, 0.3), (col.withAlphaComponent(0.35), 0.62), (col.withAlphaComponent(0), 1))
    glow?.draw(fromCenter: .zero, radius: 0, toCenter: NSPoint(x: wind * 0.7, y: -0.1), radius: 1, options: [])
    g.restoreGState()
    if dark > 0 { NSGradient(colors: [NSColor(white: 0.02, alpha: dark * 0.85), NSColor(white: 0.02, alpha: 0)])?.draw(in: NSRect(x: r.minX, y: r.minY, width: r.width, height: r.height * 0.75), angle: 90) }
    ISABarPalette.mix(col, .white, 0.5).setFill()
    for i in 0..<Int(lots * 5) {
      let a = Double(i * 73 % 97) / 97, b = Double(i * 41 % 89) / 89, s = 1 + CGFloat(i % 3) * 0.6
      NSBezierPath(ovalIn: NSRect(x: r.minX + 6 + CGFloat(a) * (r.width - 12), y: r.minY + 5 + CGFloat(b) * (r.height - 14), width: s, height: s)).fill()
    }
  }

  /// Iron Man's presets: a trim edge, two lacquer plates and the arc light between them.
  private static func armourArt(_ p: ISAThemeTables.Preset, _ r: NSRect) {
    func colour(_ key: String) -> NSColor { p.colours[key].flatMap { ISABarPalette.hex($0) } ?? .gray }
    let lac = colour("lac"), trim = colour("trim")
    let arc = p.values["cust"] == 1 ? colour("cc") : ISABarPalette.hex(ISACharacter.im.swatches[Int(p.values["sw"] ?? 0)].hex) ?? .white
    guard let g = NSGraphicsContext.current?.cgContext else { return }
    ISABarPalette.mix(arc, .black, 0.72).setFill()
    r.fill()
    /// A plate between two slanted cuts.
    func plate(_ a: CGFloat, _ b: CGFloat, _ from: NSColor, _ to: NSColor) {
      let s = r.height * 0.32, q = NSBezierPath()
      q.move(to: NSPoint(x: r.minX + a * r.width + s, y: r.minY)); q.line(to: NSPoint(x: r.minX + b * r.width + s, y: r.minY))
      q.line(to: NSPoint(x: r.minX + b * r.width, y: r.maxY)); q.line(to: NSPoint(x: r.minX + a * r.width, y: r.maxY)); q.close()
      NSGradient(starting: from, ending: to)?.draw(in: q, angle: 90)
    }
    plate(-0.4, 0.08, ISABarPalette.mix(trim, .white, 0.15), ISABarPalette.mix(trim, .black, 0.55))
    plate(0.105, 0.5, ISABarPalette.mix(lac, .white, 0.12), ISABarPalette.mix(lac, .black, 0.6))
    plate(0.525, 1.3, ISABarPalette.mix(lac, .black, 0.15), ISABarPalette.mix(lac, .black, 0.8))
    let c = NSPoint(x: r.minX + r.width * 0.76, y: r.midY)
    g.saveGState()
    g.setBlendMode(.plusLighter)
    NSGradient(colorsAndLocations: (.white, 0), (.white, 0.16), (arc, 0.36), (arc.withAlphaComponent(0), 1))?.draw(fromCenter: c, radius: 0, toCenter: c, radius: 13, options: [])
    g.restoreGState()
  }

  private func buildSaved(_ c: ISACharacter) {
    let list = ISATheme.saved
    let save: () -> Void = { [weak self] in
      guard let self else { return }
      let n = self.name.stringValue.trimmingCharacters(in: .whitespaces)
      var s = ISATheme.saved
      let title = n.isEmpty ? "\(c.name) \(s.count + 1)" : n
      s.removeAll { $0.name == title }
      guard s.count < ISATheme.mostSaved else { self.say("There is room for \(ISATheme.mostSaved) looks. Remove one first."); return }
      s.append(.init(name: title, options: ISATheme.options(c)))
      self.name.stringValue = ""
      self.message = "Saved “\(title)”."
      ISATheme.saved = s
    }
    var p: [(ISAStudioPart, CGFloat)] = [(ISAStudioLabel("Saved looks", .title, right: list.isEmpty ? "none yet" : "\(list.count) of \(ISATheme.mostSaved)"), 0), (ISAStudioField(name, ISAStudioButton("Save", .mini, save)), 8)]
    for s in list {
      p.append((ISAStudioField(ISAStudioButton(s.name + "  ·  " + s.options.character.name) { ISATheme.set(s.options); ISATheme.character = s.options.character },
                               ISAStudioButton("Remove") { ISATheme.saved = ISATheme.saved.filter { $0.name != s.name } }), 6))
    }
    let scroll = NSScrollView()
    scroll.documentView = box
    scroll.hasVerticalScroller = true
    scroll.drawsBackground = false
    scroll.wantsLayer = true
    scroll.layer?.cornerRadius = 9
    scroll.layer?.borderWidth = 1
    scroll.layer?.borderColor = ISASkin.line.cgColor
    box.autoresizingMask = [.width]
    box.isVerticallyResizable = true
    let take: (String) -> Void = { [weak self] s in let r = ISATheme.take(s); self?.say(r.message) }
    p += [(ISAStudioLabel("Share settings", .heading, right: "all themes"), 14),
          (ISAStudioFlow([ISAStudioButton("Export") { [weak self] in
            self?.box.string = ISATheme.export()
            self?.box.selectAll(nil)
            self?.say("Settings for all themes are in the box below.")
          }, ISAStudioButton("Save to file") { [weak self] in
            let s = NSSavePanel()
            s.nameFieldStringValue = "isa-character-studio.json"
            s.allowedContentTypes = [.json]
            guard s.runModal() == .OK, let u = s.url else { return }
            do { try ISATheme.export().write(to: u, atomically: true, encoding: .utf8); self?.say("Saved \(u.lastPathComponent).") } catch { self?.say("That file couldn't be saved.") }
          }, ISAStudioButton("Import") { [weak self] in take(self?.box.string ?? "") },
          ISAStudioButton("Open file") { [weak self] in
            let s = NSOpenPanel()
            s.allowedContentTypes = [.json, .plainText]
            guard s.runModal() == .OK, let u = s.url else { return }
            guard let t = try? String(contentsOf: u, encoding: .utf8) else { self?.say("That file couldn't be read."); return }
            take(t)
          }]), 3)]
    if !message.isEmpty { p.append((ISAStudioLabel(message, .note), 8)) }
    p.append((ISAStudioBox(scroll, 118), 8))
    saved.set(p)
  }

  private func say(_ s: String) { message = s; update() }

  private func buildAmbient(_ c: ISACharacter, _ k: ISAThemeKey) {
    let gr = c == .gr, iron = c == .im
    let sliders = c.sliders.map { key, dial in
      let s = ISAStudioSlider(dial.name, dial, value: ISATheme.options(c)[key], text: { ISATheme.text($0, dial.format) }) { v in ISATheme.edit(c) { $0[key] = v } }
      let rests = ["idleI", "amount", "embers", "motes", "wisps", "black", "plume", "amb", "glint"].contains(key)
      updaters.append { s.value = $0[key]; s.isOff = rests && $0["idle"] == 0 }
      return s
    }
    let rows = shown.map { control -> ISAStudioRow in
      let kk = control.key
      let r = ISAStudioRow(label(kk)) { [weak self] in self?.choose(kk); self?.fire(kk) }
      r.isOn = kk == k
      var was = ""
      updaters.append { [weak r] o in
        let f = c.effect(kk, o.control(kk).fx), now = "\(f.id) \(o.paint)"
        r?.effect = f.name
        guard now != was else { return }
        was = now
        ISAThemeThumbs.get(c, kk, f.id) { r?.image = $0 }
      }
      return r
    }
    let split = min(iron ? 4 : 5, sliders.count)
    ambient.set([(ISAStudioLabel("Ambient", .title, right: "Theme-wide, always on"), 0), (ISAStudioLabel(gr ? "Fire" : iron ? "Reactor and light" : "Smoke", .heading), 6), (ISAStudioFlow(Array(sliders[..<split]), columns: 2, gap: 14), 2),
                 (ISAStudioLabel(gr ? "Embers, smoke and air" : iron ? "Armour" : "Motes and runes", .heading), 8), (ISAStudioFlow(Array(sliders[split...]), columns: 2, gap: 14), 2),
                 (ISAStudioLabel("Every control", .heading, right: "click to edit"), 10), (ISAStudioFlow(rows, columns: 1, gap: 6), 2),
                 (ISAStudioFlow([
                  ISAStudioButton("Shuffle effects") { ISATheme.edit(c) { o in for kk in ISAThemeKey.allCases { var x = o.control(kk); x.fx = c.effects(kk).randomElement()!.id; o.controls[kk] = x } } },
                  ISAStudioButton("Signature set") { ISATheme.edit(c) { o in for kk in ISAThemeKey.allCases { var x = o.control(kk); x.fx = c.signature(kk); o.controls[kk] = x } } },
                  ISAStudioButton("Reset theme") { ISATheme.set(ISAThemeOptions(c)) }]), 12)])
  }

  private func label(_ k: ISAThemeKey) -> String {
    switch k {
    case .back, .fwd: "\(k.name) \(Int(ISACenterControls.skipSeconds))"
    default: k.name
    }
  }

  private func buildControls(_ c: ISACharacter, _ k: ISAThemeKey) {
    let gr = c == .gr, iron = c == .im, all = shown, x = ISATheme.options(c).control(k), f = c.effect(k, x.fx)
    let shape = all.first { $0.key == k }?.shape ?? .plate
    let small = (picture.face.themeView?.engine.places[ISAThemeKey.play.index]?.r ?? 40) < 32
    let dials = ISATheme.dials(c, k, f, shape, smallDisc: small)
    let edit: (@escaping (inout ISAThemeControl) -> Void) -> Void = { [weak self] change in
      ISATheme.edit(c, k, change)
      if self?.autoPreview == true { self?.fire(k, soon: true) }
    }
    func dial(_ key: String, name: String? = nil) -> ISAStudioSlider {
      if let i = Int(key) {
        let d = f.dials[i]
        let s = ISAStudioSlider(d.name, d, value: x.own(f, i), text: { ISATheme.text($0, d.format) }) { v in edit { $0.setOwn(f, i, v) } }
        updaters.append { s.value = $0.control(k).own(f, i) }
        return s
      }
      let d = ISAThemeTables.shared.first { $0.key == key }!.dial, path = ISAThemeControl.dials[key]!
      let s = ISAStudioSlider(name ?? d.name, d, value: x[keyPath: path], text: { ISATheme.text($0, d.format, window: f.window) }) { v in edit { $0[keyPath: path] = v } }
      updaters.append { o in
        let n = o.control(k)
        s.value = n[keyPath: path]
        s.isOff = key == "gap" && n.echo < 0.5 || key == "idleL" && (!n.idle || o["idle"] == 0)
      }
      return s
    }
    func pairs(_ v: [ISAStudioPart]) -> ISAStudioFlow { ISAStudioFlow(v, columns: 2, gap: 16) }

    let chips = all.map { q in
      let b = ISAStudioButton(label(q.key), .chip) { [weak self] in self?.choose(q.key) }
      b.isOn = q.key == k
      return b
    }
    let auto = ISAStudioButton("Auto-preview") { [weak self] in self?.autoPreview.toggle(); self?.update() }
    updaters.append { [weak self, weak auto] _ in auto?.isOn = self?.autoPreview ?? true }
    let head = ISAStudioFlow([ISAStudioTitle(label(k), f.name), ISAStudioButton("Preview", .main) { [weak self] in self?.fire(k) }, auto])
    let tiles = c.effects(k).map { e in
      let t = ISAStudioTile(e.name, picture: 44) { [weak self] in
        if ISATheme.options(c).control(k).fx != e.id { ISATheme.edit(c, k) { $0.fx = e.id } }
        self?.fire(k)
      }
      t.isOn = e.id == f.id
      t.toolTip = e.about
      var was = ""
      updaters.append { [weak t] o in
        let now = o.paint
        guard now != was else { return }
        was = now
        ISAThemeThumbs.get(c, k, e.id) { t?.image = $0 }
      }
      return t
    }
    let timing = ISAStudioLabel("Timing", .heading)
    updaters.append { timing.right = String(format: "%.2f s", f.window * $0.control(k).dur) }
    let curves = ISAThemeControl.curves.enumerated().map { i, n in ISAStudioButton(n, .segment) { edit { $0.curve = i } } }
    updaters.append { o in for (i, b) in curves.enumerated() { b.isOn = i == o.control(k).curve } }

    var p: [(ISAStudioPart, CGFloat)] = [(ISAStudioLabel("Controls", .title, right: "\(ISABarDesign.layout.name) · \(all.count) controls"), 0), (ISAStudioFlow(chips, gap: 6), 6), (ISAStudioLine(), 4),
      (head, 0), (ISAStudioFlow(tiles, columns: 4, gap: 6), 10), (ISAStudioLabel(f.about, .note), 8), (timing, 6),
      (pairs((dials.contains("dur") ? [dial("dur")] : []) + [dial("delay")] + (k.isButton ? [dial("echo"), dial("gap")] : [])), 2),
      (ISAStudioLabel("Motion curve", .label), 2), (ISAStudioFlow(curves, columns: 4), 2), (ISAStudioLabel("Look", .heading), 12)]
    var looks: [ISAStudioPart] = [dial("str")] + ["glow", "reach", "sparks", "smoke"].filter(dials.contains).map { dial($0) }
    if f.uses.contains("mirror") { looks.append(toggle("Mirror direction", { $0.control(k).mirror }, { v in edit { $0.mirror = v } })) }
    p.append((pairs(looks), 2))
    let own = dials.filter { Int($0) != nil }
    if !own.isEmpty { p += [(ISAStudioLabel(f.name, .heading, right: "this effect only"), 10), (pairs(own.map { dial($0) }), 2)] }
    if k == .play {
      let turn = iron ? "Spin-up" : "Rotor spin", heat = gr ? "Rotor heat" : iron ? "Core output" : "Rune ring glow", spin = dials.contains("rspin"), hot = dials.contains("rheat")
      p.append((ISAStudioLabel(iron ? "Arc reactor" : "Play button", .heading, right: "every effect"), 10))
      if spin || hot { p.append((pairs((spin ? [dial("rspin", name: turn)] : []) + (hot ? [dial("rheat", name: heat)] : [])), 2)) }
      var notes: [String] = []
      if spin { notes.append(iron ? "Spin-up sets how hard the light chases round the coils when you press." : "Rotor spin sets how far the \(gr ? "disc" : "rune ring") turns when pressed.") }
      if hot { notes.append(iron ? "Core output sets how bright the reactor burns; it powers down to a low hum when the film is paused." : gr ? "Rotor heat sets how hot its rim glows while you hover and press." : "Rune ring glow sets how bright its glyphs light.") }
      let missing = [spin ? nil : turn, hot ? nil : heat].compactMap { $0 }
      if !missing.isEmpty { notes.append("\(missing.joined(separator: " and ")) \(missing.count > 1 ? "are" : "is") not offered with this effect: it would not show.") }
      p.append((ISAStudioLabel(notes.joined(separator: " "), .note), 2))
    }
    let idle = k == .seek ? "Idle \(gr ? "fire" : iron ? "charge" : "smoke") on the bar" : k == .volS ? "Idle glow" : iron ? "Idle seam glow" : gr ? "Idle embers and smoke" : "Idle smoke and motes"
    p += [(ISAStudioLabel("At rest", .heading), 10), (pairs([toggle(idle, { $0.control(k).idle }, { v in ISATheme.edit(c, k) { $0.idle = v } }), dial("idleL")]), 2)]
    if ISATheme.options(c)["idle"] == 0 { p.append((ISAStudioLabel("Ambient effects are switched off for the whole theme (Look card), so idle settings have no effect.", .note), 2)) }

    let theme = ISAStudioButton("Theme colour") { edit { $0.colOn = false } }, mine = ISAStudioButton("Own colour") { edit { $0.colOn = true } }
    let well = ISABarActionWell()
    well.setFrameSize(NSSize(width: 44, height: 22))
    well.translatesAutoresizingMaskIntoConstraints = true
    well.setAccessibilityLabel("Own colour of this effect")
    well.changed = { v in edit { $0.col = ISABarPalette.hexString(v); $0.colOn = true } }
    updaters.append { o in
      let n = o.control(k)
      theme.isOn = !n.colOn
      mine.isOn = n.colOn
      if ISABarPalette.hexString(well.color) != n.col, let v = ISABarPalette.hex(n.col) { well.color = v }
    }
    let paste = ISAStudioButton("Paste") {
      guard let q = Self.copied else { return }
      ISATheme.edit(c, k) { $0 = Self.merge(q, into: $0, k) }
    }
    updaters.append { [weak paste] _ in paste?.isEnabled = Self.copied != nil }
    p += [(ISAStudioFlow([ISAStudioTitle("Effect colour", ""), theme, mine, well]), 6), (ISAStudioLine(), 8),
          (ISAStudioFlow([ISAStudioButton("Copy effect") { [weak self] in Self.copied = (k, ISATheme.options(c).control(k)); self?.update() }, paste,
                          ISAStudioButton("Apply to all") { let q = (from: k, control: ISATheme.options(c).control(k)); ISATheme.edit(c) { o in for kk in ISAThemeKey.allCases where kk != k { o.controls[kk] = Self.merge(q, into: o.control(kk), kk) } } },
                          ISAStudioButton("Reset control") { ISATheme.edit(c, k) { $0 = ISAThemeControl(c, k) } }], lastAtEnd: true), 0)]
    controls.set(p)
  }

  /// Another control's settings; its effect too where this kind of control has it.
  private static func merge(_ q: (from: ISAThemeKey, control: ISAThemeControl), into x: ISAThemeControl, _ k: ISAThemeKey) -> ISAThemeControl {
    var n = q.control
    let same = q.from.isButton ? k.isButton : q.from == k, there = ISATheme.character?.effects(k).contains { $0.id == n.fx } ?? false
    if !same || !there { n.fx = x.fx }
    return n
  }

  // MARK: Tests

  /// `isa-ui theme pick <title>`: clicks what has this title.
  func press(_ t: String) -> Bool {
    func all(_ v: NSView) -> [NSView] { v.isHidden ? [] : [v] + v.subviews.flatMap(all) }
    guard let b = all(self).compactMap({ $0 as? ISAStudioButton }).first(where: { $0.title.caseInsensitiveCompare(t) == .orderedSame }) else { return false }
    b.act()
    return true
  }
}

/// A name with a quiet one after it, for rows of buttons.
final class ISAStudioTitle: ISAStudioButton {
  private let sub: String
  init(_ t: String, _ sub: String) { self.sub = sub; super.init(t, .mini) {}; setAccessibilityRole(.staticText) }
  required init?(coder: NSCoder) { fatalError() }
  private var text: NSAttributedString {
    let t = NSMutableAttributedString(attributedString: sub.isEmpty ? studioText(title, 12.5, .regular, ISASkin.soft) : studioText(title, 15, .bold))
    if !sub.isEmpty { t.append(studioText("  " + sub, 12.5, .regular, ISASkin.soft)) }
    return t
  }
  override var wanted: CGFloat { ceil(text.size().width) + 6 }
  override func draw(_ dirtyRect: NSRect) { let t = text; t.draw(at: NSPoint(x: 0, y: (bounds.height - t.size().height) / 2)) }
}

/// A wide part with a button after it.
final class ISAStudioField: ISAStudioPart {
  private let main: NSView, end: ISAStudioButton
  init(_ m: NSView, _ e: ISAStudioButton) { main = m; end = e; super.init(frame: .zero); addSubview(m); addSubview(e) }
  required init?(coder: NSCoder) { fatalError() }
  override func height(_ width: CGFloat) -> CGFloat { 30 }
  override func layout() {
    super.layout()
    let w = end.wanted
    end.frame = NSRect(x: bounds.width - w, y: 0, width: w, height: 30)
    let h: CGFloat = main is NSTextField ? 24 : 30
    main.frame = NSRect(x: 0, y: (30 - h) / 2, width: bounds.width - w - 8, height: h)
  }
}
