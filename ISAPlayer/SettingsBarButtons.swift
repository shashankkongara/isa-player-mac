//
//  SettingsBarButtons.swift
//  ISA Player
//
//  Settings > Playback Bar > Buttons: one tray for each group of the bar plus one for hidden buttons.
//  Drag a button to any place in any tray; the player's bar follows while dragging. With the keyboard:
//  ← and → move the selected button, Space hides or shows it. A right click lists the same moves.
//

import Cocoa

final class ISABarArranger: NSView {
  /// Called with the change to make to the layout's style.
  var edit: (((inout ISABarStyle) -> Void) -> Void)?

  private let design: ISABarLayout
  private var style: ISABarStyle
  private var chips: [ISABarItem: Chip] = [:]
  private var trays: [NSView] = []
  private var labels: [NSTextField] = []
  private let emptyNote = NSTextField(labelWithString: "Drag a button here to hide it")
  private var height: CGFloat = 200
  private var laidOutWidth: CGFloat = 0

  private static let chipHeight: CGFloat = 30, gap: CGFloat = 6, pad: CGFloat = 7, labelHeight: CGFloat = 20

  init(design: ISABarLayout, style: ISABarStyle) {
    self.design = design
    self.style = style
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    wantsLayer = true
    for name in design.zoneNames + ["Hidden"] {
      let tray = Tray(dashed: name == "Hidden")
      let label = NSTextField(labelWithString: name)
      label.font = .systemFont(ofSize: 11, weight: .semibold)
      label.textColor = .secondaryLabelColor
      trays.append(tray)
      labels.append(label)
      addSubview(tray)
      addSubview(label)
    }
    emptyNote.font = .systemFont(ofSize: 11)
    emptyNote.textColor = .tertiaryLabelColor
    addSubview(emptyNote)
    for item in ISABarItem.allCases {
      let c = Chip(item, owner: self)
      chips[item] = c
      addSubview(c)
    }
  }

  required init?(coder: NSCoder) { fatalError() }

  override var isFlipped: Bool { true }
  override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: height) }

  func show(_ new: ISABarStyle) {
    guard new.zones != style.zones || new.hidden != style.hidden else { return }
    style = new
    arrange(animated: window != nil)
  }

  override func layout() {
    super.layout()
    if bounds.width != laidOutWidth { arrange(animated: false) }
  }

  // MARK: Places

  /// The buttons in each tray; the last tray is the hidden ones.
  private func content() -> [[ISABarItem]] {
    style.zones.indices.map { style.visible($0) } + [ISABarItem.allCases.filter { style.hidden.contains($0) }]
  }

  /// Frames for the trays and their chips, rows wrapping to the width.
  private func places(_ content: [[ISABarItem]]) -> (trays: [NSRect], chips: [ISABarItem: NSRect], height: CGFloat) {
    var y: CGFloat = 4
    var rects: [NSRect] = [], frames: [ISABarItem: NSRect] = [:]
    for items in content {
      y += Self.labelHeight
      let top = y
      var x = Self.pad, row = top + Self.pad
      for item in items {
        let w = chips[item]!.wantedWidth
        if x > Self.pad, x + w > bounds.width - Self.pad { x = Self.pad; row += Self.chipHeight + Self.gap }
        frames[item] = NSRect(x: x, y: row, width: w, height: Self.chipHeight)
        x += w + Self.gap
      }
      y = row + Self.chipHeight + Self.pad
      rects.append(NSRect(x: 0, y: top, width: bounds.width, height: y - top))
      y += 8
    }
    return (rects, frames, y)
  }

  private func arrange(animated: Bool) {
    guard bounds.width > 60 else { return }
    laidOutWidth = bounds.width
    let content = content()
    let p = places(content)
    let move = {
      for (i, t) in self.trays.enumerated() {
        (animated ? t.animator() : t).frame = p.trays[i]
        let l = self.labels[i]
        l.sizeToFit()
        (animated ? l.animator() : l).setFrameOrigin(NSPoint(x: 2, y: p.trays[i].minY - Self.labelHeight + 2))
      }
      for (item, c) in self.chips {
        c.isShown = !self.style.hidden.contains(item)
        if c !== self.dragged?.chip, let f = p.chips[item] { (animated ? c.animator() : c).frame = f }
      }
    }
    if animated {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = AccessibilityPreferences.adjustedDuration(0.18)
        context.timingFunction = CAMediaTimingFunction(name: .easeOut)
        move()
      }
    } else { move() }
    emptyNote.isHidden = !content.last!.isEmpty
    emptyNote.sizeToFit()
    emptyNote.setFrameOrigin(NSPoint(x: 12, y: p.trays.last!.midY - emptyNote.frame.height / 2))
    if height != p.height { height = p.height; invalidateIntrinsicContentSize() }
  }

  // MARK: Dragging

  private var dragged: (chip: Chip, offset: NSPoint)?

  fileprivate func beginDrag(_ chip: Chip, at p: NSPoint) {
    dragged = (chip, NSPoint(x: p.x - chip.frame.minX, y: p.y - chip.frame.minY))
    addSubview(chip)   // on top of the others
    chip.isLifted = true
    NSCursor.closedHand.push()
  }

  fileprivate func drag(to p: NSPoint) {
    guard let d = dragged else { return }
    let origin = NSPoint(x: p.x - d.offset.x, y: p.y - d.offset.y)
    d.chip.frame.origin = NSPoint(x: min(max(-10, origin.x), bounds.width - d.chip.frame.width + 10), y: origin.y)
    let item = d.chip.item
    let (zone, index) = target(for: origin, moving: item)
    let current = content().enumerated().compactMap { z, items in items.firstIndex(of: item).map { (z, $0) } }.first
    for (i, t) in trays.enumerated() { (t as? Tray)?.isTarget = i == zone }
    guard let current, current.0 != zone || (zone < style.zones.count && current.1 != index) else { return }
    edit?({ $0.place(item, in: zone < $0.zones.count ? zone : nil, at: index) })
  }

  /// The tray and place whose spot is nearest to where the chip is held, so a chip starts out exactly
  /// on its own place and every place can be reached, whatever the widths of its neighbours.
  private func target(for origin: NSPoint, moving item: ISABarItem) -> (Int, Int) {
    let others = content().map { $0.filter { $0 != item } }
    let trays = places(others).trays
    let middle = NSPoint(x: origin.x, y: origin.y + Self.chipHeight / 2)
    let zone = trays.indices.min { distance(trays[$0], middle) < distance(trays[$1], middle) } ?? 0
    let index = (0...others[zone].count).min { gap(item, others, zone, $0, origin) < gap(item, others, zone, $1, origin) } ?? 0
    return (zone, index)
  }

  private func spot(_ item: ISABarItem, _ others: [[ISABarItem]], _ zone: Int, _ index: Int) -> NSPoint {
    var with = others
    with[zone].insert(item, at: min(index, with[zone].count))
    return places(with).chips[item]!.origin
  }

  private func gap(_ item: ISABarItem, _ others: [[ISABarItem]], _ zone: Int, _ index: Int, _ origin: NSPoint) -> CGFloat {
    let f = spot(item, others, zone, index)
    return hypot(f.x - origin.x, (f.y - origin.y) * 3)
  }

  private func distance(_ r: NSRect, _ p: NSPoint) -> CGFloat { max(r.minY - p.y, p.y - r.maxY, 0) }

  fileprivate func endDrag() {
    guard let d = dragged else { return }
    NSCursor.pop()
    d.chip.isLifted = false
    dragged = nil
    trays.forEach { ($0 as? Tray)?.isTarget = false }
    arrange(animated: true)
  }

  // MARK: Moves without dragging

  fileprivate func toggle(_ item: ISABarItem) {
    edit?({ if $0.hidden.contains(item) { $0.hidden.remove(item) } else { $0.hidden.insert(item) } })
  }

  fileprivate func step(_ item: ISABarItem, _ by: Int) {
    let c = Array(content().dropLast())
    guard let z = c.firstIndex(where: { $0.contains(item) }), let i = c[z].firstIndex(of: item) else { return }
    if c[z].indices.contains(i + by) {
      edit?({ $0.place(item, in: z, at: i + by) })
    } else if c.indices.contains(z + by) {
      edit?({ $0.place(item, in: z + by, at: by > 0 ? 0 : c[z + by].count) })
    }
  }

  fileprivate func menu(for item: ISABarItem) -> NSMenu {
    let m = NSMenu()
    func add(_ title: String, _ act: @escaping () -> Void) {
      let i = ISABarMenuItem(title: title, act)
      m.addItem(i)
    }
    if style.hidden.contains(item) {
      add("Show") { [weak self] in self?.toggle(item) }
    } else {
      add("Move Left") { [weak self] in self?.step(item, -1) }
      add("Move Right") { [weak self] in self?.step(item, 1) }
    }
    m.addItem(.separator())
    for (z, name) in design.zoneNames.enumerated() where style.hidden.contains(item) || !style.zones[z].contains(item) {
      add("Move to “\(name)”") { [weak self] in self?.edit?({ $0.place(item, in: z, at: .max) }) }
    }
    if !style.hidden.contains(item) { add("Hide") { [weak self] in self?.toggle(item) } }
    return m
  }

  /// Tests: drags a button to a tray and place through the real mouse path.
  func simulateDrag(_ item: ISABarItem, zone: Int, index: Int) {
    let chip = chips[item]!
    let others = content().map { $0.filter { $0 != item } }
    let spot = spot(item, others, zone, index)
    let from = NSPoint(x: chip.frame.midX, y: chip.frame.midY)
    let to = NSPoint(x: spot.x + chip.frame.width / 2, y: spot.y + chip.frame.height / 2)
    scrollToVisible(bounds)
    window?.simulateDrag(from: convert(from, to: nil), to: convert(to, to: nil))
  }

  // MARK: Tray

  private final class Tray: NSView {
    private let dashed: Bool
    var isTarget = false { didSet { if isTarget != oldValue { needsDisplay = true } } }
    init(dashed: Bool) { self.dashed = dashed; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }
    override func setFrameSize(_ s: NSSize) { super.setFrameSize(s); needsDisplay = true }
    override func draw(_ dirtyRect: NSRect) {
      let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.75, dy: 0.75), xRadius: 10, yRadius: 10)
      if isTarget { NSColor.controlAccentColor.withAlphaComponent(0.14).setFill() }
      else { NSColor.labelColor.withAlphaComponent(dashed ? 0.02 : 0.05).setFill() }
      path.fill()
      if dashed { path.setLineDash([4, 4], count: 2, phase: 0) }
      (isTarget ? NSColor.controlAccentColor : NSColor.labelColor.withAlphaComponent(0.16)).setStroke()
      path.stroke()
    }
  }

  // MARK: Chip

  final class Chip: NSView {
    let item: ISABarItem
    private weak var owner: ISABarArranger?
    var isShown = true { didSet { if isShown != oldValue { needsDisplay = true; describe() } } }
    var isLifted = false {
      didSet {
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = isLifted ? 0.5 : 0
        layer?.shadowRadius = 8
        layer?.shadowOffset = CGSize(width: 0, height: 3)
        needsDisplay = true
      }
    }
    private var hovering = false { didSet { if hovering != oldValue { needsDisplay = true } } }
    private var downAt: NSPoint?
    private var moved = false
    private let text: NSAttributedString
    let wantedWidth: CGFloat

    init(_ item: ISABarItem, owner: ISABarArranger) {
      self.item = item
      self.owner = owner
      text = NSAttributedString(string: item.name, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.labelColor])
      wantedWidth = ceil(text.size().width) + 62
      super.init(frame: .zero)
      wantsLayer = true
      layer?.masksToBounds = false
      toolTip = "Drag to move. Right-click for more."
      setAccessibilityElement(true)
      setAccessibilityRole(.button)
      describe()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func describe() {
      setAccessibilityLabel("\(item.name), \(isShown ? "shown" : "hidden")")
      setAccessibilityHelp("Left and right arrow keys move it, Space hides or shows it")
      setAccessibilityCustomActions([
        NSAccessibilityCustomAction(name: "Move left") { [weak self] in self.map { $0.owner?.step($0.item, -1) }; return true },
        NSAccessibilityCustomAction(name: "Move right") { [weak self] in self.map { $0.owner?.step($0.item, 1) }; return true },
      ])
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    /// The small × or + at the end.
    private var switchRect: NSRect { NSRect(x: bounds.maxX - 25, y: 0, width: 25, height: bounds.height) }

    override func draw(_ dirtyRect: NSRect) {
      let r = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
      if isLifted {
        NSColor.controlBackgroundColor.setFill(); r.fill()
        NSColor.controlAccentColor.withAlphaComponent(0.35).setFill(); r.fill()
      } else {
        NSColor.labelColor.withAlphaComponent(isShown ? (hovering ? 0.18 : 0.12) : (hovering ? 0.09 : 0.05)).setFill(); r.fill()
      }
      (isLifted ? NSColor.controlAccentColor : NSColor.labelColor.withAlphaComponent(0.12)).setStroke()
      r.stroke()
      let alpha: CGFloat = isShown || isLifted ? 1 : 0.55
      var ink = NSColor.labelColor
      effectiveAppearance.performAsCurrentDrawingAppearance { ink = NSColor.labelColor.usingColorSpace(.sRGB)?.withAlphaComponent(1) ?? .white }
      item.glyph.draw(center: NSPoint(x: 19, y: bounds.midY), size: 17, color: ink, alpha: alpha)
      let t = NSMutableAttributedString(attributedString: text)
      t.addAttribute(.foregroundColor, value: NSColor.labelColor.withAlphaComponent(alpha), range: NSRange(location: 0, length: t.length))
      t.draw(at: NSPoint(x: 34, y: (bounds.height - t.size().height) / 2))
      let sign = NSBezierPath(), c = NSPoint(x: switchRect.midX - 1, y: bounds.midY), a: CGFloat = 3.2
      if isShown {
        sign.move(to: NSPoint(x: c.x - a, y: c.y - a)); sign.line(to: NSPoint(x: c.x + a, y: c.y + a))
        sign.move(to: NSPoint(x: c.x + a, y: c.y - a)); sign.line(to: NSPoint(x: c.x - a, y: c.y + a))
      } else {
        sign.move(to: NSPoint(x: c.x - a - 1, y: c.y)); sign.line(to: NSPoint(x: c.x + a + 1, y: c.y))
        sign.move(to: NSPoint(x: c.x, y: c.y - a - 1)); sign.line(to: NSPoint(x: c.x, y: c.y + a + 1))
      }
      sign.lineWidth = 1.5
      sign.lineCapStyle = .round
      NSColor.labelColor.withAlphaComponent(hovering ? 0.8 : 0.4).setStroke()
      sign.stroke()
    }

    override func updateTrackingAreas() {
      trackingAreas.forEach(removeTrackingArea)
      addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

    override func mouseDown(with event: NSEvent) {
      window?.makeFirstResponder(self)
      downAt = event.locationInWindow
      moved = false
    }
    override func mouseDragged(with event: NSEvent) {
      guard let downAt, let owner else { return }
      if !moved {
        guard hypot(event.locationInWindow.x - downAt.x, event.locationInWindow.y - downAt.y) > 3 else { return }
        moved = true
        owner.beginDrag(self, at: owner.convert(downAt, from: nil))
      }
      _ = autoscroll(with: event)
      owner.drag(to: owner.convert(event.locationInWindow, from: nil))
    }
    override func mouseUp(with event: NSEvent) {
      defer { downAt = nil }
      if moved { owner?.endDrag(); return }
      let p = convert(event.locationInWindow, from: nil)
      if bounds.contains(p), switchRect.contains(p) || (event.clickCount == 1 && !isShown) { owner?.toggle(item) }
    }
    override func menu(for event: NSEvent) -> NSMenu? { owner?.menu(for: item) }
    override func keyDown(with event: NSEvent) {
      switch event.keyCode {
      case 123: owner?.step(item, -1)
      case 124: owner?.step(item, 1)
      case 49: owner?.toggle(item)
      default: super.keyDown(with: event)
      }
    }
    override func accessibilityPerformPress() -> Bool { owner?.toggle(item); return true }
  }
}

/// A menu item that calls a closure.
final class ISABarMenuItem: NSMenuItem {
  private let act: () -> Void
  init(title: String, _ act: @escaping () -> Void) {
    self.act = act
    super.init(title: title, action: #selector(run), keyEquivalent: "")
    target = self
  }
  required init(coder: NSCoder) { fatalError() }
  @objc private func run() { act() }
}

extension NSWindow {
  /// Tests: a press, a drag and a release sent through the window like real ones.
  func simulateDrag(from: NSPoint, to: NSPoint) {
    func send(_ type: NSEvent.EventType, _ p: NSPoint) {
      NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: windowNumber,
                         context: nil, eventNumber: 0, clickCount: 1, pressure: 1).map(sendEvent)
    }
    send(.leftMouseDown, from)
    for i in 1...20 {
      let k = CGFloat(i) / 20
      send(.leftMouseDragged, NSPoint(x: from.x + (to.x - from.x) * k, y: from.y + (to.y - from.y) * k))
    }
    send(.leftMouseUp, to)
  }
}
