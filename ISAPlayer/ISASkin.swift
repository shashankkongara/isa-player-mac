//
//  ISASkin.swift
//  ISA Player
//
//  One look for everything that isn't the film: windows, sidebars, lists, buttons, sliders, switches and
//  menus take the character theme's colours (or the playback bar's own colour without a theme).
//  Standard controls are dressed when they come on screen, so windows made elsewhere need no changes:
//  a control keeps its class and behaviour, only the drawing of its cell is replaced.
//

import Cocoa

enum ISASkin {
  // MARK: Colours

  private typealias Look = (key: String, page: NSColor, card: NSColor, cardEnd: NSColor, accent: NSColor, line: NSColor, tone: NSColor)
  private static var kept: Look?
  private static var now: Look {
    let o = ISATheme.current
    let accent = o.flatMap { ISABarPalette.hex($0.hex) } ?? ISABarDesign.palette.mid
    let key = (o?.character.rawValue ?? "-") + ISABarPalette.hexString(accent) + (o.map { $0.character == .im ? $0.lacquer + $0.trim : "" } ?? "")
    if let kept, kept.key == key { return kept }
    // Iron Man's windows are the inside of the armour: the lacquer's tone in the dark, its trim along the edges, the arc light for what is chosen.
    let iron = o?.character == .im, tone = iron ? o.flatMap { ISABarPalette.hex($0.lacquer) } ?? accent : accent
    func dark(_ v: Int, _ tint: CGFloat) -> NSColor { ISABarPalette.mix(ISABarPalette.hex(v), tone, tint) }
    let t: CGFloat = o == nil ? 0.006 : iron ? 0.05 : 0.011
    let line = iron ? ISABarPalette.mix(ISABarPalette.hex(0x262629), o.flatMap { ISABarPalette.hex($0.trim) } ?? accent, 0.2) : ISABarPalette.mix(ISABarPalette.hex(0x262629), accent, 0.08)
    let made: Look = (key, dark(0x070708, t), dark(0x141416, t * 1.6), dark(0x101012, t), accent, line, iron ? ISABarPalette.mix(tone, .black, 0.25) : accent)
    kept = made
    return made
  }

  static var accent: NSColor { now.accent }
  static var page: NSColor { now.page }
  static var card: NSColor { now.card }
  static var cardEnd: NSColor { now.cardEnd }
  static var line: NSColor { now.line }
  private static var warm: CGFloat { ISATheme.character == .im ? 5 : 1 }
  static var field: NSColor { ISABarPalette.mix(ISABarPalette.hex(0x0B0B0D), now.tone, 0.015 * warm) }
  static var raised: NSColor { ISABarPalette.mix(ISABarPalette.hex(0x1D1D20), now.tone, 0.02 * warm) }
  /// Fill and edge of what is chosen.
  static var chosen: NSColor { ISABarPalette.mix(ISABarPalette.hex(0x121214), accent, 0.2) }
  static var chosenEdge: NSColor { ISABarPalette.mix(ISABarPalette.hex(0x121214), accent, 0.75) }
  static let ink = NSColor(srgbRed: 0.95, green: 0.94, blue: 0.93, alpha: 1)
  static let soft = NSColor(white: 1, alpha: 0.62)
  static let faint = NSColor(white: 1, alpha: 0.4)
  /// Text on a fill of the accent colour.
  static var onAccent: NSColor {
    let c = accent.usingColorSpace(.sRGB) ?? accent
    return 0.3 * c.redComponent + 0.59 * c.greenComponent + 0.11 * c.blueComponent > 0.42 ? ISABarPalette.hex(0x0B0B0D) : .white
  }

  static func box(_ r: NSRect, _ radius: CGFloat, fill: NSColor?, edge: NSColor? = nil, width: CGFloat = 1) {
    if let fill { fill.setFill(); NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill() }
    if let edge {
      let p = NSBezierPath(roundedRect: r.insetBy(dx: width / 2, dy: width / 2), xRadius: radius - width / 2, yRadius: radius - width / 2)
      p.lineWidth = width
      edge.setStroke()
      p.stroke()
    }
  }

  // MARK: Dressing

  /// Called once at launch.
  static func install() {
    hook(NSControl.self, #selector(NSView.viewDidMoveToWindow), #selector(NSControl.isaControlMoved))
    hook(NSVisualEffectView.self, #selector(NSView.viewDidMoveToWindow), #selector(NSVisualEffectView.isaEffectMoved))
    // Newer systems paint controls through layers and hosted views; a dressed control draws itself.
    for c in [NSButton.self, NSSegmentedControl.self, NSSlider.self] as [AnyClass] {
      hook(c, #selector(getter: NSView.wantsUpdateLayer), #selector(getter: NSControl.isaWantsUpdateLayer))
      hook(c, #selector(NSView.didAddSubview(_:)), #selector(NSControl.isaDidAddSubview(_:)))
    }
    hook(NSSlider.self, #selector(NSView.setNeedsDisplay(_:)), #selector(NSControl.isaSetNeedsDisplay(_:)))
    swap(NSTableRowView.self, #selector(NSTableRowView.drawSelection(in:)), #selector(NSTableRowView.isaDrawSelection(in:)))
    swap(NSMenu.self, #selector(NSMenu.popUp(positioning:at:in:)), #selector(NSMenu.isaPopUp(positioning:at:in:)))
    if let meta = object_getClass(NSMenu.self) {
      swap(meta, #selector(NSMenu.popUpContextMenu(_:with:for:)), #selector(NSMenu.isaPopUpContextMenu(_:with:for:)))
    }
    let n = NotificationCenter.default
    n.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main) { ($0.object as? NSWindow).map(paint) }
    n.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { ($0.object as? NSWindow).map(paint) }
    for name in [Notification.Name.isaThemeChanged, .isaBarDesignChanged] { n.addObserver(forName: name, object: nil, queue: .main) { _ in recolour() } }
  }

  /// Adds or replaces a method; the inherited one stays reachable under the new name.
  private static func hook(_ c: AnyClass, _ old: Selector, _ new: Selector) {
    guard let a = class_getInstanceMethod(c, old), let b = class_getInstanceMethod(c, new) else { return }
    if class_addMethod(c, old, method_getImplementation(b), method_getTypeEncoding(b)) {
      class_replaceMethod(c, new, method_getImplementation(a), method_getTypeEncoding(a))
    } else { method_exchangeImplementations(a, b) }
  }
  private static func swap(_ c: AnyClass, _ old: Selector, _ new: Selector) { hook(c, old, new) }

  private static let painted = NSMapTable<NSWindow, NSString>.weakToStrongObjects()
  private static func recolour() { NSApp.windows.forEach(paint) }

  /// Repaints a window made or closed under another theme; does nothing when it is up to date.
  static func paint(_ w: NSWindow) {
    dress(w)
    guard painted.object(forKey: w) as String? != now.key else { return }
    painted.setObject(now.key as NSString, forKey: w)
    (w as? SettingsWindow)?.tintSidebar()
    func walk(_ v: NSView) {
      if let c = v as? NSControl { c.isaDress() } else if let e = v as? NSVisualEffectView { e.isaTint() } else if v is NSTableRowView || v is ISASkinned { v.needsDisplay = true }
      (v as? ISASkinned)?.skinChanged()
      v.subviews.forEach(walk)
    }
    w.contentView.map(walk)
  }

  /// Windows of the player itself and system panels keep their own background.
  static func dress(_ w: NSWindow) {
    guard ours(w), !(w.windowController is PlayerWindowController) else { return }
    if w.appearance?.name != .darkAqua { w.appearance = NSAppearance(named: .darkAqua) }
    if w.isOpaque || w.styleMask.contains(.titled), w.backgroundColor != page { w.backgroundColor = page }
  }

  static func ours(_ w: NSWindow?) -> Bool {
    guard let w else { return false }
    if w is NSSavePanel || w is NSColorPanel || w is NSFontPanel || w is ISAMenuList.Panel { return false }
    // Alerts and the updater's windows are the system's own.
    return !(NSStringFromClass(type(of: w)).hasPrefix("_NSAlert") || NSStringFromClass(type(of: w)).hasPrefix("NSRemote"))
  }
}

/// Own views that keep colours in layers and set them again when the theme changes.
protocol ISASkinned: NSView { func skinChanged() }

/// Draws a control's cell where the system only shows its own hosted view.
final class ISACellPaint: NSView {
  override var isFlipped: Bool { superview?.isFlipped ?? false }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override func draw(_ dirtyRect: NSRect) { if let c = superview as? NSControl { c.cell?.draw(withFrame: bounds, in: c) } }
}

extension NSControl {
  fileprivate var isDressed: Bool { cell is ISASliderCell || cell is ISAButtonCell || cell is ISAPopUpCell || cell is ISASegmentedCell }
  fileprivate func hideHosted() { for v in subviews where NSStringFromClass(type(of: v)).contains("Hosting") { v.isHidden = true } }

  @objc var isaWantsUpdateLayer: Bool { isDressed ? false : self.isaWantsUpdateLayer }
  @objc func isaDidAddSubview(_ v: NSView) {
    isaDidAddSubview(v)
    if isDressed { hideHosted() }
  }

  @objc func isaControlMoved() {
    isaControlMoved()   // the original
    if window != nil { isaDress() }
  }

  fileprivate func isaDress() {
    guard ISASkin.ours(window), window?.windowController is PlayerWindowController == false || ISATheme.character != nil || isDressed else { return }
    func turn(_ from: AnyClass, _ to: AnyClass) {
      guard let c = cell else { return }
      if type(of: c) == from { object_setClass(c, to) }
    }
    switch self {
    case is NSPopUpButton: turn(NSPopUpButtonCell.self, ISAPopUpCell.self)
    case let b as NSButton:
      turn(NSButtonCell.self, ISAButtonCell.self)
      if b.cell is ISAButtonCell, !b.isBordered, b.contentTintColor == .controlAccentColor { b.contentTintColor = ISASkin.accent }
    case is NSSlider: turn(NSSliderCell.self, ISASliderCell.self)
    case is NSSegmentedControl: turn(NSSegmentedCell.self, ISASegmentedCell.self)
    case let t as NSTableView:
      if t.usesAlternatingRowBackgroundColors { t.usesAlternatingRowBackgroundColors = false }
      if t.backgroundColor != .clear { t.backgroundColor = window?.windowController is PlayerWindowController ? .clear : ISASkin.field }
      t.gridColor = ISASkin.line
      if let h = t.headerView, h.appearance == nil { h.appearance = NSAppearance(named: .darkAqua) }
    case let t as NSTextField where t.isEditable && t.isBezeled && !(t is NSSearchField) && !(t is NSComboBox):
      t.focusRingType = .none
      turn(NSTextFieldCell.self, ISAFieldCell.self)
      t.drawsBackground = false
    default: return
    }
    if isDressed { hideHosted() }
    if cell is ISASliderCell, !subviews.contains(where: { $0 is ISACellPaint }) {
      let p = ISACellPaint(frame: bounds)
      p.autoresizingMask = [.width, .height]
      addSubview(p)
    }
    subviews.first { $0 is ISACellPaint }?.needsDisplay = true
    needsDisplay = true
  }

  @objc func isaSetNeedsDisplay(_ r: NSRect) {
    isaSetNeedsDisplay(r)
    if cell is ISASliderCell { subviews.first { $0 is ISACellPaint }?.needsDisplay = true }
  }
}

extension NSVisualEffectView {
  @objc func isaEffectMoved() {
    isaEffectMoved()
    if window != nil { isaTint() }
  }

  /// A veil of the theme's page colour over the system's grey glass.
  fileprivate func isaTint() {
    guard ISASkin.ours(window), material != .titlebar else { return }
    // Without a theme the player's own panels stay as they are.
    if window?.windowController is PlayerWindowController, ISATheme.character == nil {
      subviews.first { $0 is ISAVeil }?.removeFromSuperview()
      return
    }
    appearance = NSAppearance(named: .darkAqua)
    wantsLayer = true
    let veil: ISAVeil
    if let v = subviews.first(where: { $0 is ISAVeil }) as? ISAVeil { veil = v } else {
      veil = ISAVeil(frame: bounds)
      veil.autoresizingMask = [.width, .height]
      addSubview(veil, positioned: .below, relativeTo: nil)
    }
    veil.skinChanged()
  }
}

final class ISAVeil: NSView, ISASkinned {
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  func skinChanged() {
    wantsLayer = true
    layer?.backgroundColor = ISASkin.page.withAlphaComponent(0.72).cgColor
  }
}

extension NSTableRowView {
  @objc func isaDrawSelection(in dirtyRect: NSRect) {
    guard ISASkin.ours(window) else { isaDrawSelection(in: dirtyRect); return }
    let list = superview as? NSTableView
    let inset: CGFloat = list?.style == .plain || list?.style == .fullWidth ? 0 : 6
    ISASkin.box(bounds.insetBy(dx: inset, dy: 1), inset == 0 ? 4 : 8, fill: ISASkin.chosen, edge: ISASkin.chosenEdge.withAlphaComponent(0.8))
  }
}

extension NSColor {
  /// The theme's accent, looked up each time it is drawn.
  static let isaAccent = NSColor(name: "isaAccent") { _ in ISASkin.accent }
}

// MARK: - Cells: no stored properties, so an existing cell can take these classes

final class ISASliderCell: NSSliderCell {
  override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {
    guard sliderType == .linear else { super.draw(withFrame: cellFrame, in: controlView); return }
    let up = controlView.isFlipped
    drawBar(inside: barRect(flipped: up), flipped: up)
    if numberOfTickMarks > 1 {
      NSColor(white: 1, alpha: 0.3 * on).setFill()
      for i in 0..<numberOfTickMarks {
        let r = rectOfTickMark(at: i)
        NSBezierPath(ovalIn: NSRect(x: r.midX - 1, y: r.midY - 1, width: 2, height: 2)).fill()
      }
    }
    drawKnob(knobRect(flipped: up))
  }

  private var on: CGFloat { isEnabled ? 1 : 0.4 }

  override func barRect(flipped: Bool) -> NSRect {
    var r = super.barRect(flipped: flipped)
    guard sliderType == .linear else { return r }
    if isVertical { r.origin.x = r.midX - 1.5; r.size.width = 3 } else { r.origin.y = r.midY - 1.5; r.size.height = 3 }
    return r
  }

  override func drawBar(inside rect: NSRect, flipped: Bool) {
    guard sliderType == .linear else { super.drawBar(inside: rect, flipped: flipped); return }
    ISASkin.box(rect, 1.5, fill: NSColor(white: 1, alpha: 0.13 * on))
    let k = knobRect(flipped: flipped)
    var done = rect
    if isVertical {
      if flipped { done.origin.y = k.midY; done.size.height = max(0, rect.maxY - k.midY) } else { done.size.height = max(0, k.midY - rect.minY) }
    } else { done.size.width = max(0, k.midX - rect.minX) }
    ISASkin.box(done, 1.5, fill: ISASkin.accent.withAlphaComponent(on))
  }

  override func drawKnob(_ knobRect: NSRect) {
    guard sliderType == .linear else { super.drawKnob(knobRect); return }
    let d = min(controlSize == .regular || controlSize == .large ? 15 : 12, min(knobRect.width, knobRect.height))
    let r = NSRect(x: knobRect.midX - d / 2, y: knobRect.midY - d / 2, width: d, height: d)
    let ring = NSBezierPath(ovalIn: r)
    ISABarPalette.mix(ISASkin.page, ISASkin.accent, isHighlighted ? 0.85 : 0.6).withAlphaComponent(isEnabled ? 1 : 0.6).setFill()
    ring.fill()
    NSColor.white.withAlphaComponent(on).setFill()
    NSBezierPath(ovalIn: r.insetBy(dx: 2.5, dy: 2.5)).fill()
  }
}

final class ISAButtonCell: NSButtonCell {
  private var isMain: Bool { keyEquivalent == "\r" }
  /// Checkbox or radio button: the standard cell keeps these as a picture.
  private var kind: UInt { responds(to: NSSelectorFromString("_buttonType")) ? (value(forKey: "buttonType") as? NSNumber)?.uintValue ?? 0 : 0 }
  private var isMark: Bool { !isBordered && (kind == NSButton.ButtonType.switch.rawValue || kind == NSButton.ButtonType.radio.rawValue) }
  private var isRound: Bool { bezelStyle == .circular || bezelStyle == .helpButton }
  private var plain: Bool { bezelStyle == .disclosure || bezelStyle == .pushDisclosure }

  override func drawBezel(withFrame frame: NSRect, in controlView: NSView) {
    guard isBordered, !plain else { super.drawBezel(withFrame: frame, in: controlView); return }
    let lit = state == .on && (showsStateBy.contains(.changeBackgroundCellMask) || showsStateBy.contains(.changeGrayCellMask))
    let area = isRound ? frame : controlView.alignmentRect(forFrame: controlView.frame).offsetBy(dx: -controlView.frame.minX, dy: -controlView.frame.minY)
    var r = area.intersection(controlView.bounds).insetBy(dx: 0.5, dy: 0.5)
    if isRound { let d = min(r.width, r.height); r = NSRect(x: r.midX - d / 2, y: r.midY - d / 2, width: d, height: d) }
    let radius = isRound ? r.height / 2 : min(8, r.height * 0.32), a: CGFloat = isEnabled ? 1 : 0.45
    let fill = isMain ? ISASkin.accent : lit ? ISASkin.chosen : ISASkin.raised
    ISASkin.box(r, radius, fill: (isHighlighted ? ISABarPalette.mix(fill, .white, 0.14) : fill).withAlphaComponent(a),
                edge: isMain ? nil : (lit ? ISASkin.chosenEdge : ISABarPalette.mix(ISASkin.line, .white, 0.08)).withAlphaComponent(a))
  }

  override func drawTitle(_ title: NSAttributedString, withFrame frame: NSRect, in controlView: NSView) -> NSRect {
    guard title.length > 0 else { return super.drawTitle(title, withFrame: frame, in: controlView) }
    let t = NSMutableAttributedString(attributedString: title), all = NSRange(location: 0, length: t.length)
    if isBordered, isMain { t.addAttribute(.foregroundColor, value: ISASkin.onAccent.withAlphaComponent(isEnabled ? 1 : 0.5), range: all) }
    return super.drawTitle(t, withFrame: frame, in: controlView)
  }

  override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {
    guard isMark, let image else { super.draw(withFrame: cellFrame, in: controlView); return }
    drawImage(image, withFrame: imageRect(forBounds: cellFrame), in: controlView)
    if imagePosition != .imageOnly { _ = drawTitle(attributedTitle, withFrame: titleRect(forBounds: cellFrame), in: controlView) }
  }

  override func drawImage(_ image: NSImage, withFrame frame: NSRect, in controlView: NSView) {
    guard isMark else { super.drawImage(image, withFrame: frame, in: controlView); return }
    let d = min(15, frame.width, frame.height), r = NSRect(x: frame.midX - d / 2, y: frame.midY - d / 2, width: d, height: d)
    let radio = kind == NSButton.ButtonType.radio.rawValue, on = state != .off, a: CGFloat = isEnabled ? 1 : 0.4
    ISASkin.box(r, radio ? d / 2 : 4, fill: (on ? ISASkin.accent : ISASkin.field).withAlphaComponent(a), edge: on ? nil : ISABarPalette.mix(ISASkin.line, .white, 0.2))
    guard on else { return }
    ISASkin.onAccent.withAlphaComponent(a).set()
    if radio { NSBezierPath(ovalIn: r.insetBy(dx: d * 0.32, dy: d * 0.32)).fill(); return }
    let p = NSBezierPath()
    p.lineWidth = 1.8
    p.lineCapStyle = .round
    p.lineJoinStyle = .round
    let up: CGFloat = controlView.isFlipped ? 1 : -1
    if state == .mixed { p.move(to: NSPoint(x: r.minX + d * 0.28, y: r.midY)); p.line(to: NSPoint(x: r.maxX - d * 0.28, y: r.midY)) } else {
      p.move(to: NSPoint(x: r.minX + d * 0.25, y: r.midY + up * d * 0.03))
      p.line(to: NSPoint(x: r.minX + d * 0.43, y: r.midY + up * d * 0.2))
      p.line(to: NSPoint(x: r.minX + d * 0.76, y: r.midY - up * d * 0.2))
    }
    p.stroke()
  }
}

final class ISAPopUpCell: NSPopUpButtonCell {
  override func drawBezel(withFrame frame: NSRect, in controlView: NSView) {
    guard isBordered else { super.drawBezel(withFrame: frame, in: controlView); return }
    let r = controlView.alignmentRect(forFrame: controlView.frame).offsetBy(dx: -controlView.frame.minX, dy: -controlView.frame.minY)
      .intersection(controlView.bounds).insetBy(dx: 0.5, dy: 0.5)
    let a: CGFloat = isEnabled ? 1 : 0.45
    ISASkin.box(r, min(8, r.height * 0.32), fill: (isHighlighted ? ISASkin.chosen : ISASkin.raised).withAlphaComponent(a), edge: ISABarPalette.mix(ISASkin.line, .white, 0.08).withAlphaComponent(a))
    guard arrowPosition != .noArrow else { return }
    let p = NSBezierPath(), x = r.maxX - 12, up: CGFloat = controlView.isFlipped ? 1 : -1
    p.lineWidth = 1.5
    p.lineCapStyle = .round
    p.lineJoinStyle = .round
    p.move(to: NSPoint(x: x - 3.5, y: r.midY - up * 1.7)); p.line(to: NSPoint(x: x, y: r.midY + up * 1.8)); p.line(to: NSPoint(x: x + 3.5, y: r.midY - up * 1.7))
    ISASkin.accent.withAlphaComponent(a).setStroke()
    p.stroke()
  }

  override func drawBorderAndBackground(withFrame cellFrame: NSRect, in controlView: NSView) { drawBezel(withFrame: cellFrame, in: controlView) }

  override func attachPopUp(withFrame cellFrame: NSRect, in controlView: NSView) {
    guard let menu, let window = controlView.window, ISAMenuList.canShow(menu) else { super.attachPopUp(withFrame: cellFrame, in: controlView); return }
    NotificationCenter.default.post(name: NSPopUpButtonCell.willPopUpNotification, object: self)
    let r = window.convertToScreen(controlView.convert(controlView.bounds, to: nil))
    // A pull-down's first item is its title.
    let hidden = pullsDown && !(menu.items.first?.isHidden ?? true) ? menu.items.first : nil
    let picked = ISAMenuList.run(menu, at: NSPoint(x: r.minX, y: r.minY - 4), from: r, width: r.width, current: pullsDown ? nil : selectedItem, without: hidden)
    guard let picked else { return }
    if !pullsDown { select(picked) }
    if let action = picked.action, let target = picked.target, action != self.action || target !== self.target { NSApp.sendAction(action, to: target, from: picked) }
    else if let action = self.action ?? picked.action { NSApp.sendAction(action, to: self.target, from: controlView) }
    (controlView as? NSPopUpButton)?.synchronizeTitleAndSelectedItem()
    pushBinding(controlView)
  }

  /// Bound pop-up buttons (old windows) write their choice back, as a click in the system's menu does.
  private func pushBinding(_ v: NSView) {
    for name in [NSBindingName.selectedTag, .selectedIndex, .selectedObject, .selectedValue] {
      guard let info = v.infoForBinding(name), let o = info[.observedObject] as? NSObject, let path = info[.observedKeyPath] as? String else { continue }
      var value: Any?
      switch name {
      case .selectedTag: value = selectedItem?.tag
      case .selectedIndex: value = indexOfSelectedItem
      case .selectedObject: value = selectedItem?.representedObject
      default: value = selectedItem?.title
      }
      if let t = (info[.options] as? [NSBindingOption: Any])?[.valueTransformer] as? ValueTransformer { value = t.reverseTransformedValue(value) }
      o.setValue(value, forKeyPath: path)
    }
  }
}

final class ISASegmentedCell: NSSegmentedCell {
  override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {
    guard let c = controlView as? NSSegmentedControl, segmentCount > 0 else { super.draw(withFrame: cellFrame, in: controlView); return }
    let r = controlView.bounds.insetBy(dx: 0.5, dy: max(0.5, (controlView.bounds.height - 26) / 2)), radius = min(8, r.height * 0.34)
    ISASkin.box(r, radius, fill: ISASkin.field, edge: ISASkin.line)
    // Widths as set; what is left is shared by the segments that size themselves.
    let set = (0..<segmentCount).map { width(forSegment: $0) }, free = set.filter { $0 <= 0 }.count
    let rest = max(0, r.width - set.reduce(0, +)), stretch = free == 0 ? r.width / max(1, set.reduce(0, +)) : 1
    var x = r.minX
    for i in 0..<segmentCount {
      let w = set[i] > 0 ? set[i] * stretch : rest / CGFloat(free), box = NSRect(x: x, y: r.minY, width: w, height: r.height).insetBy(dx: 2, dy: 2)
      x += w
      let on = isSelected(forSegment: i), a: CGFloat = isEnabled && isEnabled(forSegment: i) && c.isEnabled ? 1 : 0.4
      if on { ISASkin.box(box, radius - 1, fill: ISASkin.chosen, edge: ISASkin.chosenEdge) }
      let ink = (on ? ISASkin.ink : ISASkin.soft).withAlphaComponent(a * (on ? 1 : 0.7))
      if let label = label(forSegment: i), !label.isEmpty {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        style.alignment = .center
        let t = NSAttributedString(string: label, attributes: [.font: NSFont.systemFont(ofSize: controlSize == .regular ? 12 : 11, weight: on ? .semibold : .medium), .foregroundColor: ink, .paragraphStyle: style])
        let h = ceil(t.size().height)
        t.draw(in: NSRect(x: box.minX + 3, y: box.midY - h / 2, width: box.width - 6, height: h))
      } else if let image = image(forSegment: i) {
        let k = min(1, (box.height - 4) / max(1, image.size.height)), size = NSSize(width: image.size.width * k, height: image.size.height * k)
        (image.isTemplate ? image.tinted(on ? ISASkin.accent : ink) : image)
          .draw(in: NSRect(x: box.midX - size.width / 2, y: box.midY - size.height / 2, width: size.width, height: size.height), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
      }
    }
  }
}

final class ISAFieldCell: NSTextFieldCell {
  override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {
    let edit = (controlView as? NSTextField)?.currentEditor() != nil
    ISASkin.box(controlView.bounds.insetBy(dx: 0.5, dy: 0.5), min(7, controlView.bounds.height * 0.3), fill: ISASkin.field, edge: edit ? ISASkin.chosenEdge : ISABarPalette.mix(ISASkin.line, .white, 0.08))
    drawInterior(withFrame: cellFrame, in: controlView)
  }
}

// MARK: - Switch

/// The standard switch in the theme's colour.
class ISASwitch: NSSwitch, ISASkinned {
  private final class Paint: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) {
      guard let s = superview as? NSSwitch else { return }
      let on = s.state == .on, a: CGFloat = s.isEnabled ? 1 : 0.4
      let h = min(bounds.height, s.controlSize == .regular || s.controlSize == .large ? 20 : 16), w = min(bounds.width, h * 1.72)
      let r = NSRect(x: bounds.maxX - w, y: bounds.midY - h / 2, width: w, height: h)
      ISASkin.box(r, h / 2, fill: (on ? ISASkin.accent : NSColor(white: 1, alpha: 0.17)).withAlphaComponent(on ? a : 0.17 * a), edge: on ? nil : NSColor(white: 1, alpha: 0.08))
      let d = h - 5
      NSColor.white.withAlphaComponent(on ? a : 0.85 * a).setFill()
      NSBezierPath(ovalIn: NSRect(x: on ? r.maxX - d - 2.5 : r.minX + 2.5, y: r.midY - d / 2, width: d, height: d)).fill()
    }
  }
  private let paint = Paint()

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    paint.frame = bounds
    paint.autoresizingMask = [.width, .height]
    addSubview(paint)
    hideOwn()
  }
  convenience init() { self.init(frame: NSRect(x: 0, y: 0, width: 38, height: 22)) }
  required init?(coder: NSCoder) { fatalError() }

  private func hideOwn() { for v in subviews where v !== paint { v.alphaValue = 0 } }
  override func didAddSubview(_ subview: NSView) { super.didAddSubview(subview); if subview !== paint { subview.alphaValue = 0 } }
  override func layout() { super.layout(); paint.frame = bounds; hideOwn() }
  override var state: NSControl.StateValue { didSet { paint.needsDisplay = true } }
  override var isEnabled: Bool { didSet { paint.needsDisplay = true } }
  override func mouseDown(with event: NSEvent) { super.mouseDown(with: event); paint.needsDisplay = true }
  override func setNeedsDisplay(_ invalidRect: NSRect) { super.setNeedsDisplay(invalidRect); paint.needsDisplay = true }
  func skinChanged() { paint.needsDisplay = true }
}

// MARK: - Menus

extension NSMenu {
  @objc func isaPopUp(positioning item: NSMenuItem?, at p: NSPoint, in view: NSView?) -> Bool {
    guard ISAMenuList.canShow(self) else { return isaPopUp(positioning: item, at: p, in: view) }
    let at = view.flatMap { v in v.window?.convertPoint(toScreen: v.convert(p, to: nil)) } ?? p
    return ISAMenuList.act(on: ISAMenuList.run(self, at: at, from: nil, width: 0, current: item))
  }

  @objc class func isaPopUpContextMenu(_ menu: NSMenu, with event: NSEvent, for view: NSView) {
    guard ISAMenuList.canShow(menu) else { isaPopUpContextMenu(menu, with: event, for: view); return }
    let at = event.window.map { $0.convertPoint(toScreen: event.locationInWindow) } ?? NSEvent.mouseLocation
    _ = ISAMenuList.act(on: ISAMenuList.run(menu, at: at, from: nil, width: 0, current: nil))
  }
}

/// Shows an NSMenu as a list in the theme's look: submenus, keys, ticks, scrolling, typing the first letters.
final class ISAMenuList: NSView {
  final class Panel: NSPanel { override var canBecomeKey: Bool { false } }

  static func canShow(_ m: NSMenu) -> Bool { !m.items.contains { $0.view != nil } }

  /// Runs the chosen item as a menu would.
  static func act(on item: NSMenuItem?) -> Bool {
    guard let item, let menu = item.menu else { return false }
    let i = menu.index(of: item)
    if i >= 0 { menu.performActionForItem(at: i) }
    return true
  }

  private struct Line { let item: NSMenuItem; let rect: NSRect }
  private let menuShown: NSMenu
  private let current: NSMenuItem?
  private var lines: [Line] = []
  fileprivate var lit: NSMenuItem? { didSet { if lit !== oldValue { needsDisplay = true } } }
  private(set) var wanted = NSSize.zero
  private let marks: Bool, pictures: Bool

  override var isFlipped: Bool { true }

  init(_ m: NSMenu, width: CGFloat, current: NSMenuItem?, without: NSMenuItem?) {
    m.delegate?.menuNeedsUpdate?(m)
    m.update()
    menuShown = m
    self.current = current
    let items = m.items.filter { !$0.isHidden && $0 !== without && !$0.isAlternate }
    marks = current != nil || items.contains { $0.state != .off }
    pictures = items.contains { $0.image != nil }
    super.init(frame: .zero)
    var w = max(width, 140), y: CGFloat = 6
    for i in items {
      let h: CGFloat = i.isSeparatorItem ? 11 : i.attributedTitle.map { max(27, ceil($0.size().height) + 10) } ?? 27
      if !i.isSeparatorItem {
        let key = Self.key(i)
        w = max(w, left(i) + ceil(title(i).size().width) + (key.isEmpty ? 0 : 28 + ceil(keyText(key, false).size().width)) + (i.submenu == nil ? 18 : 34))
      }
      lines.append(Line(item: i, rect: NSRect(x: 0, y: y, width: 0, height: h)))
      y += h
    }
    w = min(w, 460)
    lines = lines.map { Line(item: $0.item, rect: NSRect(x: 0, y: $0.rect.minY, width: w, height: $0.rect.height)) }
    wanted = NSSize(width: w, height: y + 6)
    setFrameSize(wanted)
    setAccessibilityRole(.menu)
  }

  required init?(coder: NSCoder) { fatalError() }

  private static func isHeader(_ i: NSMenuItem) -> Bool { if #available(macOS 14.0, *) { return i.isSectionHeader }; return false }
  private func left(_ i: NSMenuItem) -> CGFloat { 14 + (marks ? 18 : 0) + (pictures ? 24 : 0) + CGFloat(i.indentationLevel) * 12 }

  private func title(_ i: NSMenuItem) -> NSAttributedString {
    let on = i.isEnabled || i.submenu != nil, header = Self.isHeader(i)
    let ink = header ? ISASkin.faint : on ? (i === lit ? .white : ISASkin.ink) : ISASkin.faint
    if let a = i.attributedTitle {
      let t = NSMutableAttributedString(attributedString: a)
      a.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: a.length)) { v, r, _ in if v == nil || v as? NSColor == .labelColor || v as? NSColor == .textColor { t.addAttribute(.foregroundColor, value: ink, range: r) } }
      a.enumerateAttribute(.font, in: NSRange(location: 0, length: a.length)) { v, r, _ in if v == nil { t.addAttribute(.font, value: NSFont.menuFont(ofSize: 13), range: r) } }
      return t
    }
    return NSAttributedString(string: i.title, attributes: [.font: header ? NSFont.systemFont(ofSize: 11, weight: .semibold) : isChosen(i) ? NSFont.systemFont(ofSize: 13, weight: .semibold) : NSFont.menuFont(ofSize: 13), .foregroundColor: ink])
  }

  private func isChosen(_ i: NSMenuItem) -> Bool { i.state == .on || i === current }
  private func keyText(_ s: String, _ lit: Bool) -> NSAttributedString { NSAttributedString(string: s, attributes: [.font: NSFont.menuFont(ofSize: 12), .foregroundColor: lit ? ISASkin.ink : ISASkin.faint]) }

  private static func key(_ i: NSMenuItem) -> String {
    guard !i.keyEquivalent.isEmpty else { return "" }
    let m = i.keyEquivalentModifierMask
    var s = (m.contains(.control) ? "⌃" : "") + (m.contains(.option) ? "⌥" : "")
    let upper = i.keyEquivalent.count == 1 && i.keyEquivalent != i.keyEquivalent.lowercased()
    s += (m.contains(.shift) || upper ? "⇧" : "") + (m.contains(.command) ? "⌘" : "")
    let names: [String: String] = ["\r": "↩", "\u{1b}": "esc", "\t": "⇥", " ": "Space", "\u{8}": "⌫", "\u{7f}": "⌫", "\u{f700}": "↑", "\u{f701}": "↓", "\u{f702}": "←", "\u{f703}": "→", "\u{f728}": "⌦"]
    if let n = names[i.keyEquivalent] { return s + n }
    if let c = i.keyEquivalent.unicodeScalars.first?.value, c >= 0xF704, c <= 0xF726 { return s + "F\(c - 0xF703)" }
    return s + i.keyEquivalent.uppercased()
  }

  override func draw(_ dirtyRect: NSRect) {
    for l in lines where l.rect.intersects(dirtyRect) {
      let i = l.item, r = l.rect
      if i.isSeparatorItem { ISASkin.line.setFill(); NSRect(x: 12, y: r.midY - 0.5, width: r.width - 24, height: 1).fill(); continue }
      let hot = i === lit
      if hot { ISASkin.box(r.insetBy(dx: 6, dy: 0.5), 7, fill: ISASkin.chosen, edge: ISASkin.chosenEdge.withAlphaComponent(0.8)) }
      if isChosen(i) || i.state == .mixed {
        NSAttributedString(string: i.state == .mixed ? "–" : "✓", attributes: [.font: NSFont.systemFont(ofSize: 12.5, weight: .bold), .foregroundColor: ISASkin.accent]).draw(at: NSPoint(x: 14, y: r.midY - 8))
      }
      let x = left(i)
      if let image = i.image {
        let k = min(1, 17 / max(image.size.width, image.size.height, 1)), s = NSSize(width: image.size.width * k, height: image.size.height * k)
        (image.isTemplate ? image.tinted(hot ? .white : ISASkin.soft) : image).draw(in: NSRect(x: x - 24 + (18 - s.width) / 2, y: r.midY - s.height / 2, width: s.width, height: s.height), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
      }
      var right = r.maxX - 14
      if i.submenu != nil {
        let p = NSBezierPath()
        p.move(to: NSPoint(x: right - 4, y: r.midY - 4)); p.line(to: NSPoint(x: right, y: r.midY)); p.line(to: NSPoint(x: right - 4, y: r.midY + 4))
        p.lineWidth = 1.6
        (hot ? ISASkin.accent : ISASkin.faint).setStroke()
        p.stroke()
        right -= 16
      }
      let key = Self.key(i)
      if !key.isEmpty { let t = keyText(key, hot), s = t.size(); t.draw(at: NSPoint(x: right - s.width, y: r.midY - s.height / 2)); right -= s.width + 14 }
      let t = NSMutableAttributedString(attributedString: title(i)), h = ceil(t.size().height), style = NSMutableParagraphStyle()
      style.lineBreakMode = .byTruncatingMiddle
      if t.string.contains("\n") == false { t.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: t.length)) }
      t.draw(in: NSRect(x: x, y: r.midY - h / 2, width: max(10, right - x + 2), height: h))
    }
  }

  private func usable(_ i: NSMenuItem) -> Bool { !i.isSeparatorItem && !Self.isHeader(i) && (i.isEnabled || i.submenu != nil) }
  fileprivate func item(at p: NSPoint) -> NSMenuItem? { lines.first { $0.rect.contains(p) }.flatMap { usable($0.item) ? $0.item : nil } }
  fileprivate func rect(of i: NSMenuItem) -> NSRect { lines.first { $0.item === i }?.rect ?? .zero }

  fileprivate func move(_ by: Int) {
    let all = lines.map(\.item).filter(usable)
    guard !all.isEmpty else { return }
    let i = all.firstIndex { $0 === lit }
    show(all[i.map { ($0 + by + all.count) % all.count } ?? (by > 0 ? 0 : all.count - 1)])
  }
  fileprivate func show(_ i: NSMenuItem) { lit = i; scrollToVisible(rect(of: i).insetBy(dx: 0, dy: -8)) }
  fileprivate func find(_ start: String) { if let l = lines.first(where: { usable($0.item) && $0.item.title.lowercased().hasPrefix(start) }) { show(l.item) } }

  // MARK: On screen

  private static func panel(_ list: ISAMenuList, at p: NSPoint, from r: NSRect?, beside: NSRect?) -> Panel {
    let screen = (NSScreen.screens.first { $0.frame.contains(p) } ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1400, height: 900)
    let size = NSSize(width: list.wanted.width, height: min(list.wanted.height, screen.height - 16))
    var o = NSPoint(x: p.x, y: p.y - size.height)
    if o.x + size.width > screen.maxX - 6 { o.x = beside.map { $0.minX - size.width + 4 } ?? screen.maxX - 6 - size.width }
    o.x = max(screen.minX + 6, o.x)
    // No room below: above the button, or up to the screen's edge.
    if o.y < screen.minY + 6 { o.y = r.flatMap { $0.maxY + 4 + size.height < screen.maxY ? $0.maxY + 4 : nil } ?? screen.minY + 6 }
    let w = Panel(contentRect: NSRect(origin: o, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    w.level = .popUpMenu
    w.isOpaque = false
    w.backgroundColor = .clear
    w.hasShadow = true
    w.collectionBehavior = [.transient, .fullScreenAuxiliary, .canJoinAllSpaces]
    w.appearance = NSAppearance(named: .darkAqua)
    let back = NSView(frame: NSRect(origin: .zero, size: size))
    back.wantsLayer = true
    back.layer?.cornerRadius = 11
    back.layer?.masksToBounds = true
    back.layer?.backgroundColor = ISASkin.card.withAlphaComponent(0.985).cgColor
    back.layer?.borderWidth = 1
    back.layer?.borderColor = ISABarPalette.mix(ISASkin.line, ISASkin.accent, 0.28).cgColor
    let scroll = NSScrollView(frame: back.bounds)
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = list.wanted.height > size.height
    scroll.scrollerStyle = .overlay
    scroll.documentView = list
    back.addSubview(scroll)
    w.contentView = back
    return w
  }

  /// The menu as a picture (tests).
  static func preview(_ m: NSMenu, current: NSMenuItem? = nil, lit: NSMenuItem? = nil, width: CGFloat = 0) -> NSView {
    let l = ISAMenuList(m, width: width, current: current, without: nil)
    l.lit = lit
    return panel(l, at: .zero, from: nil, beside: nil).contentView!
  }

  /// Shows the menu and waits for a choice; nil when it is dismissed.
  static func run(_ menu: NSMenu, at p: NSPoint, from r: NSRect?, width: CGFloat, current: NSMenuItem?, without: NSMenuItem? = nil) -> NSMenuItem? {
    var levels: [(list: ISAMenuList, panel: Panel)] = []
    func open(_ m: NSMenu, at p: NSPoint, from r: NSRect?, beside: NSRect?, width: CGFloat, current: NSMenuItem?, without: NSMenuItem?) {
      let l = ISAMenuList(m, width: width, current: current, without: without)
      guard !l.lines.isEmpty else { return }
      m.delegate?.menuWillOpen?(m)
      let w = panel(l, at: p, from: r, beside: beside)
      levels.append((l, w))
      w.orderFrontRegardless()
      if let current { l.show(current) }
    }
    func close(to n: Int) {
      while levels.count > n { let l = levels.removeLast(); l.panel.orderOut(nil); l.list.menuShown.delegate?.menuDidClose?(l.list.menuShown) }
    }
    func openSub(_ n: Int) {
      guard let i = levels[n].list.lit, let sub = i.submenu, canShow(sub) else { return }
      let l = levels[n], rect = l.panel.convertToScreen(l.list.convert(l.list.rect(of: i), to: nil))
      open(sub, at: NSPoint(x: l.panel.frame.maxX - 4, y: rect.maxY + 6), from: nil, beside: l.panel.frame, width: 0, current: nil, without: nil)
    }
    open(menu, at: p, from: r, beside: nil, width: width, current: current, without: without)
    guard !levels.isEmpty else { return nil }
    defer { close(to: 0) }
    let began = CACurrentMediaTime(), active = NSApp.isActive, start = NSEvent.mouseLocation
    var typed = "", typedAt = 0.0, moved = false
    while true {
      guard let e = NSApp.nextEvent(matching: .any, until: Date(timeIntervalSinceNow: 0.5), inMode: .eventTracking, dequeue: true) else {
        if active, !NSApp.isActive { return nil }
        continue
      }
      if active, !NSApp.isActive { return nil }
      let mouse = NSEvent.mouseLocation, n = levels.lastIndex { $0.panel.frame.contains(mouse) }
      func under(_ n: Int) -> NSMenuItem? { let l = levels[n]; return l.list.item(at: l.list.convert(l.panel.convertPoint(fromScreen: mouse), from: nil)) }
      switch e.type {
      case .mouseMoved, .leftMouseDragged, .rightMouseDragged:
        if hypot(mouse.x - start.x, mouse.y - start.y) > 4 { moved = true }
        guard moved, let n else { break }
        let i = under(n)
        if i !== levels[n].list.lit {
          levels[n].list.lit = i
          close(to: n + 1)
          openSub(n)
        }
      case .leftMouseUp, .rightMouseUp:
        // The release of the click that opened the list doesn't choose.
        guard moved || CACurrentMediaTime() - began > 0.35, let n, let i = under(n) else { break }
        if i.submenu == nil { return i }
        if levels.count == n + 1 { levels[n].list.lit = i; openSub(n) }
      case .leftMouseDown, .rightMouseDown, .otherMouseDown:
        if n == nil { return nil }
        moved = true
      case .scrollWheel:
        if let n { levels[n].list.enclosingScrollView?.scrollWheel(with: e) }
      case .keyDown:
        let top = levels.count - 1, l = levels[top].list
        switch e.keyCode {
        case 53: return nil
        case 125: l.move(1)
        case 126: l.move(-1)
        case 124: openSub(top); if levels.count > top + 1 { levels[top + 1].list.move(1) }
        case 123: if top > 0 { close(to: top) }
        case 36, 76, 49:
          guard let i = l.lit else { break }
          if i.submenu == nil { return i }
          openSub(top)
        default:
          guard let s = e.charactersIgnoringModifiers?.lowercased(), !s.isEmpty else { break }
          let now = CACurrentMediaTime()
          typed = now - typedAt < 0.8 ? typed + s : s
          typedAt = now
          l.find(typed)
        }
      case .keyUp, .flagsChanged: break
      default: NSApp.sendEvent(e)
      }
    }
  }
}
