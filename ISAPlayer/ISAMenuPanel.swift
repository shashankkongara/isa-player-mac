//
//  ISAMenuPanel.swift
//  ISA Player
//
//  The pop-up panels of the control bar (audio, subtitles, playback speed), drawn in the same
//  style as the bar instead of the standard Mac menu: dark and translucent, sized for the screen
//  the window is on, opening from the button with a short spring and closing with a fade.
//
//  A panel closes when a choice is made, on a click anywhere else, on Esc, or when the window
//  changes size. While one is open the controls stay on screen.
//

import Cocoa

final class ISAMenuPanel: NSView, ISASkinned {
  /// Nearly solid: no live blur over a playing film.
  func skinChanged() {
    effect.layer?.backgroundColor = ISASkin.card.withAlphaComponent(0.96).cgColor
    effect.layer?.borderColor = ISABarPalette.mix(ISASkin.line, ISASkin.accent, 0.3).cgColor
    heading.textColor = ISASkin.ink
  }

  struct Item {
    var title: String
    var detail: String? = nil
    var checked = false
    var symbol: String? = nil
    /// Keep the panel open after this item is picked.
    var staysOpen = false
    /// Shown on the right (e.g. "100%" or "+0.2 s").
    var value: String? = nil
    /// − and + buttons on the right instead of a click on the row. Both keep the panel open.
    var stepper: (minus: () -> Void, plus: () -> Void)? = nil
    /// A slider under the title, dragged continuously (`value` shows `text(value)`).
    var slider: Slider? = nil
    /// A click on the row waits for a key and passes it here (mpv key name); Esc cancels.
    var recordKey: ((String) -> Void)? = nil
    /// A small round button on the right with a job of its own; the panel stays open.
    var button: (symbol: String, name: String, action: () -> Void)? = nil
    /// The row is a text to type in, saved with Return or a click elsewhere; Esc leaves it as it was.
    var field: (text: String, placeholder: String, save: (String) -> Void)? = nil
    var action: () -> Void = {}
  }

  struct Slider {
    var value: Double
    var range: ClosedRange<Double>
    var text: (Double) -> String
    var changed: (Double) -> Void
  }

  /// A row is waiting for a key (the panel's Esc doesn't close it meanwhile).
  static var recordingKey = false

  struct Section {
    var title: String? = nil
    var items: [Item]
  }

  /// The button that opened the panel (a click on it again closes the panel).
  weak var anchor: NSView?
  var onClose: (() -> Void)?

  private let effect = NSView()
  private let scroll = NSScrollView()
  private let content = ISAFlippedView()
  private let heading = NSTextField(labelWithString: "")
  private let scale: CGFloat
  private var monitor: Any?
  private(set) var isClosing = false

  /// Rebuilds the sections after a choice that keeps the panel open (to show the new state).
  var rebuild: (() -> [Section])?
  /// The panel grows and shrinks with its rows.
  var fitsRows = false
  /// Set before `reload` when other rows come: they are shown from the top.
  var startsAtTop = false
  /// The keyboard writes into one of the rows.
  var isTyping: Bool { (window?.firstResponder as? NSText)?.isDescendant(of: self) ?? false }
  private func endTyping() { if isTyping { window?.makeFirstResponder(nil) } }
  private var limits: (low: CGFloat, height: CGFloat) = (0, 0)

  init(title: String, sections: [Section], scale: CGFloat) {
    self.scale = scale
    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    layer?.shadowColor = NSColor.black.cgColor
    layer?.shadowOpacity = 0.55
    layer?.shadowRadius = 18 * scale
    layer?.shadowOffset = CGSize(width: 0, height: -6 * scale)

    effect.appearance = NSAppearance(named: .darkAqua)
    effect.wantsLayer = true
    effect.layer?.cornerRadius = 14 * scale
    effect.layer?.masksToBounds = true
    effect.layer?.borderWidth = 1
    skinChanged()
    addSubview(effect)

    heading.stringValue = title
    heading.font = .systemFont(ofSize: round(15 * scale), weight: .semibold)
    heading.textColor = .white
    effect.addSubview(heading)

    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.scrollerStyle = .overlay
    scroll.autohidesScrollers = true
    scroll.borderType = .noBorder
    scroll.documentView = content
    effect.addSubview(scroll)

    build(sections)
  }

  required init?(coder: NSCoder) { fatalError() }

  // MARK: Content

  private var rows: [ISAMenuRow] = []
  private var naturalWidth: CGFloat = 0
  private var contentHeight: CGFloat = 0
  private var pad: CGFloat { round(8 * scale) }

  private func build(_ sections: [Section]) {
    var y: CGFloat = 0
    var widest: CGFloat = 0
    for (index, section) in sections.enumerated() where !section.items.isEmpty {
      if index > 0 {
        let line = NSBox()
        line.boxType = .custom
        line.borderWidth = 0
        line.fillColor = ISASkin.line
        line.frame = NSRect(x: pad + 4 * scale, y: y + round(6 * scale), width: 0, height: 1)
        line.autoresizingMask = [.width]
        content.addSubview(line)
        y += round(13 * scale)
      }
      if let title = section.title {
        let label = NSTextField(labelWithString: title.uppercased())
        label.font = .systemFont(ofSize: round(11 * scale), weight: .semibold)
        label.textColor = NSColor(white: 1, alpha: 0.5)
        label.frame = NSRect(x: pad + round(10 * scale), y: y + round(4 * scale), width: 400 * scale, height: round(16 * scale))
        content.addSubview(label)
        y += round(24 * scale)
      }
      for item in section.items {
        let row = ISAMenuRow(item: item, scale: scale,
                             onPick: { [weak self] row in self?.picked(row) },
                             onStep: { [weak self] in self?.reload() })
        row.frame = NSRect(x: pad, y: y, width: 0, height: row.preferredHeight)
        row.autoresizingMask = [.width]
        content.addSubview(row)
        rows.append(row)
        widest = max(widest, row.preferredWidth)
        y += row.preferredHeight + round(2 * scale)
      }
    }
    contentHeight = y
    let headingWidth = heading.intrinsicContentSize.width + round(36 * scale)
    naturalWidth = min(round(480 * scale), max(round(250 * scale), widest + 2 * pad, headingWidth))
  }

  private func picked(_ row: ISAMenuRow) {
    guard !isClosing else { return }
    row.item.action()
    if row.item.staysOpen { reload() } else { close() }
  }

  /// Show the panel's current state again (after a stepper or a toggle).
  func reload() {
    guard let rebuild, !isClosing else { return }
    // Let the player apply the change first.
    DispatchQueue.main.async { [weak self] in
      guard let self, !self.isClosing else { return }
      self.endTyping()
      let scrollY = self.startsAtTop ? 0 : self.scroll.contentView.bounds.origin.y
      self.startsAtTop = false
      self.content.subviews.forEach { $0.removeFromSuperview() }
      self.rows = []
      self.build(rebuild())
      if self.fitsRows { self.setHeight() }
      self.layoutContent()
      self.scroll.contentView.scroll(to: NSPoint(x: 0, y: max(0, min(scrollY, self.contentHeight - self.scroll.frame.height))))
    }
  }

  private func layoutContent() {
    let width = bounds.width
    content.frame = NSRect(x: 0, y: 0, width: width, height: max(contentHeight, scroll.frame.height))
    for view in content.subviews { view.frame.size.width = width - 2 * pad - (view is NSBox ? 8 * scale : 0) }
  }

  /// Tests: the first view of a type in the panel.
  func isaFind<T: NSView>(_ type: T.Type) -> T? {
    func walk(_ v: NSView) -> T? { if let t = v as? T { return t }; for s in v.subviews { if let t = walk(s) { return t } }; return nil }
    return walk(self)
  }

  /// Move the sliders to `value` (a change made elsewhere while the panel is open).
  func setSliderValue(_ value: Double) { rows.forEach { $0.setSliderValue(value) } }

  // MARK: Placement

  /// Show above `button`, inside `host` (the window's content view), staying clear of `floor`
  /// (the top of the control bar between two x positions, in `host` coordinates).
  func show(in host: NSView, above button: NSView, floor floorOver: (ClosedRange<CGFloat>) -> CGFloat) {
    anchor = button
    let width = naturalWidth
    let buttonRect = button.convert(button.bounds, to: host)
    let margin = round(12 * scale)
    let x = min(max(margin, buttonRect.midX - width / 2), host.bounds.width - width - margin)
    let floor = floorOver(x...(x + width))
    limits = (floor + round(6 * scale), max(round(140 * scale), host.bounds.height - floor - round(56 * scale)))
    frame = NSRect(x: x, y: limits.low, width: width, height: 0)
    setHeight()
    layoutContent()
    host.addSubview(self, positioned: .above, relativeTo: nil)
    // Bring the checked row into view.
    if startsAtTop {
      startsAtTop = false
    } else if let checked = rows.first(where: { $0.item.checked }) {
      content.scrollToVisible(checked.frame.insetBy(dx: 0, dy: -20 * scale))
    }
    appear(from: buttonRect.midX - x)
    installMonitor()
  }

  private func setHeight() {
    let headingHeight = round(44 * scale), width = frame.width
    let height = min(limits.height, headingHeight + contentHeight + pad)
    frame = NSRect(x: frame.minX, y: limits.low, width: width, height: height)
    effect.frame = bounds
    heading.frame = NSRect(x: round(18 * scale), y: height - headingHeight + round(12 * scale),
                           width: width - round(36 * scale), height: round(22 * scale))
    scroll.frame = NSRect(x: 0, y: pad / 2, width: width, height: height - headingHeight - pad / 2)
  }

  private func appear(from originX: CGFloat) {
    guard let layer else { return }
    // Grow out of the button: scaled about the point above it.
    var start = CATransform3DMakeTranslation(originX, 0, 0)
    start = CATransform3DScale(start, 0.9, 0.9, 1)
    start = CATransform3DTranslate(start, -originX, -10 * scale, 0)
    let spring = CASpringAnimation(keyPath: "transform")
    spring.fromValue = start
    spring.toValue = CATransform3DIdentity
    spring.damping = 22
    spring.stiffness = 320
    spring.mass = 1
    spring.duration = spring.settlingDuration
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = 0
    fade.toValue = 1
    fade.duration = 0.14
    layer.add(spring, forKey: "isa.appear")
    layer.add(fade, forKey: "isa.fade")
  }

  func close(animated: Bool = true) {
    guard !isClosing else { return }
    endTyping()
    isClosing = true
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
    onClose?()
    rows.forEach { $0.stopRecording() }
    guard animated, let layer else { removeFromSuperview(); return }
    CATransaction.begin()
    CATransaction.setCompletionBlock { [weak self] in self?.removeFromSuperview() }
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = 1
    fade.toValue = 0
    fade.duration = 0.12
    fade.fillMode = .forwards
    fade.isRemovedOnCompletion = false
    var end = CATransform3DMakeTranslation(0, -6 * scale, 0)
    end = CATransform3DScale(end, 0.98, 0.98, 1)
    let shrink = CABasicAnimation(keyPath: "transform")
    shrink.toValue = end
    shrink.duration = 0.12
    shrink.fillMode = .forwards
    shrink.isRemovedOnCompletion = false
    layer.add(fade, forKey: "isa.close")
    layer.add(shrink, forKey: "isa.shrink")
    CATransaction.commit()
  }

  private func installMonitor() {
    monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
      guard let self, !self.isClosing else { return event }
      if event.type == .keyDown {
        if ISAMenuPanel.recordingKey { return event }
        if event.keyCode == 53, !self.isTyping { self.close(); return nil }   // Esc
        return event
      }
      guard event.window === self.window else { self.close(); return event }
      let inPanel = self.bounds.contains(self.convert(event.locationInWindow, from: nil))
      if inPanel { return event }
      if let anchor = self.anchor, anchor.bounds.contains(anchor.convert(event.locationInWindow, from: nil)) {
        // A click on the button that opened it: just close.
        self.close()
        return nil
      }
      self.close()
      return event
    }
  }

  // Clicks inside the panel stay inside it.
  override func mouseDown(with event: NSEvent) { endTyping() }
  override func rightMouseDown(with event: NSEvent) {}
  override func rightMouseUp(with event: NSEvent) {}
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }
}

final class ISAFlippedView: NSView {
  override var isFlipped: Bool { true }
}

// MARK: - Row

final class ISAMenuRow: NSView, NSTextFieldDelegate {
  let item: ISAMenuPanel.Item
  private let scale: CGFloat
  private let onPick: (ISAMenuRow) -> Void
  private let titleLabel: NSTextField
  private let detailLabel: NSTextField?
  private let mark = NSImageView()
  private let valueLabel: NSTextField?
  private var stepButtons: [ISAStepButton] = []
  private var slider: NSSlider?
  private var field: NSTextField?
  /// What was saved from the field since the row was built.
  private var savedText: String?
  private let fieldBox = NSView()
  private var keyMonitor: Any?
  private let onStep: () -> Void

  var preferredHeight: CGFloat {
    if slider != nil { return round(62 * scale) }
    return round((detailLabel == nil ? 36 : 50) * scale)
  }
  var preferredWidth: CGFloat {
    let text = max(titleLabel.intrinsicContentSize.width, detailLabel?.intrinsicContentSize.width ?? 0)
    return max(ceil(text) + round(58 * scale) + trailingWidth, field == nil ? 0 : round(330 * scale))
  }

  private var trailingWidth: CGFloat {
    var w: CGFloat = 0
    if let valueLabel { w += ceil(valueLabel.intrinsicContentSize.width) + round(12 * scale) }
    if !stepButtons.isEmpty { w += round((CGFloat(stepButtons.count) * 36 - 6) * scale) }
    return w
  }

  init(item: ISAMenuPanel.Item, scale: CGFloat, onPick: @escaping (ISAMenuRow) -> Void, onStep: @escaping () -> Void) {
    self.item = item
    self.scale = scale
    self.onPick = onPick
    self.onStep = onStep
    titleLabel = NSTextField(labelWithString: item.title)
    titleLabel.font = .systemFont(ofSize: round(14 * scale), weight: item.checked ? .semibold : .regular)
    titleLabel.textColor = ISASkin.ink
    titleLabel.lineBreakMode = .byTruncatingTail
    if let detail = item.detail, !detail.isEmpty {
      let label = NSTextField(labelWithString: detail)
      label.font = .systemFont(ofSize: round(11.5 * scale))
      label.textColor = ISASkin.soft
      label.lineBreakMode = .byTruncatingTail
      detailLabel = label
    } else {
      detailLabel = nil
    }
    if let value = item.value {
      let label = NSTextField(labelWithString: value)
      label.font = .monospacedDigitSystemFont(ofSize: round(13 * scale), weight: .medium)
      label.textColor = ISASkin.accent
      label.alignment = .right
      valueLabel = label
    } else {
      valueLabel = nil
    }
    super.init(frame: .zero)
    if let valueLabel { addSubview(valueLabel) }
    if let stepper = item.stepper {
      for (symbol, act) in [("minus", stepper.minus), ("plus", stepper.plus)] {
        let b = ISAStepButton(symbol: symbol, scale: scale) { act(); onStep() }
        addSubview(b)
        stepButtons.append(b)
      }
    }
    if let b = item.button {
      let v = ISAStepButton(symbol: b.symbol, name: b.name, scale: scale) { b.action(); onStep() }
      addSubview(v)
      stepButtons.append(v)
    }
    if let f = item.field {
      let v = NSTextField(string: f.text)
      v.placeholderAttributedString = NSAttributedString(string: f.placeholder, attributes: [.font: NSFont.systemFont(ofSize: round(14 * scale)), .foregroundColor: ISASkin.soft])
      v.font = .systemFont(ofSize: round(14 * scale))
      v.textColor = ISASkin.ink
      v.isBordered = false
      v.focusRingType = .none
      v.drawsBackground = false
      fieldBox.wantsLayer = true
      fieldBox.layer?.backgroundColor = ISASkin.ink.withAlphaComponent(0.1).cgColor
      fieldBox.layer?.cornerRadius = 6 * scale
      addSubview(fieldBox)
      v.usesSingleLineMode = true
      v.cell?.isScrollable = true
      v.appearance = NSAppearance(named: .darkAqua)
      v.setAccessibilityLabel(item.title)
      v.delegate = self
      addSubview(v)
      field = v
    }
    if let spec = item.slider {
      let sl = NSSlider(value: spec.value, minValue: spec.range.lowerBound, maxValue: spec.range.upperBound,
                        target: self, action: #selector(sliderMoved(_:)))
      sl.isContinuous = true
      sl.controlSize = scale > 1.3 ? .regular : .small
      sl.appearance = NSAppearance(named: .darkAqua)
      addSubview(sl)
      slider = sl
    }
    wantsLayer = true
    layer?.cornerRadius = 8 * scale
    addSubview(titleLabel)
    if let detailLabel { addSubview(detailLabel) }
    let symbol = item.checked ? "checkmark" : item.symbol
    if let symbol {
      let config = NSImage.SymbolConfiguration(pointSize: round(13 * scale), weight: item.checked ? .bold : .regular)
      mark.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(config)
      mark.contentTintColor = item.checked ? ISASkin.accent : ISASkin.soft
      addSubview(mark)
    }
    if item.checked {
      layer?.backgroundColor = ISASkin.chosen.withAlphaComponent(0.75).cgColor
      layer?.borderWidth = 1
      layer?.borderColor = ISASkin.chosenEdge.withAlphaComponent(0.7).cgColor
    }
    toolTip = [item.title, item.detail].compactMap { $0 }.joined(separator: "\n")
    setAccessibilityRole(.menuItem)
    setAccessibilityLabel(item.title)
  }

  required init?(coder: NSCoder) { fatalError() }

  override var isFlipped: Bool { true }

  func controlTextDidEndEditing(_ note: Notification) {
    guard let field, let f = item.field, field.stringValue != savedText ?? f.text else { return }
    savedText = field.stringValue
    f.save(field.stringValue)
  }

  func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
    switch command {
    case #selector(NSResponder.insertNewline(_:)): break
    case #selector(NSResponder.cancelOperation(_:)): textView.string = savedText ?? item.field?.text ?? ""
    default: return false
    }
    window?.makeFirstResponder(nil)
    return true
  }

  @objc private func sliderMoved(_ sender: NSSlider) {
    guard let spec = item.slider else { return }
    spec.changed(sender.doubleValue)
    valueLabel?.stringValue = spec.text(sender.doubleValue)
    needsLayout = true
  }

  /// Show a new value (the zoom moved by other means while the panel is open).
  func setSliderValue(_ v: Double) {
    guard let slider, let spec = item.slider, !(slider.cell?.isHighlighted ?? false) else { return }
    slider.doubleValue = v
    valueLabel?.stringValue = spec.text(v)
    needsLayout = true
  }

  private func startRecording() {
    guard keyMonitor == nil, let record = item.recordKey else { return }
    ISAMenuPanel.recordingKey = true
    valueLabel?.stringValue = "Press a key…"
    needsLayout = true
    keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
      guard let self else { return event }
      if event.keyCode != 53 {   // Esc cancels
        let key = ISAZoomKeys.key(for: event)
        if !key.isEmpty { record(key) }
      }
      self.stopRecording()
      self.onStep()
      return nil
    }
  }

  func stopRecording() {
    if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
    keyMonitor = nil
    ISAMenuPanel.recordingKey = false
  }

  override func layout() {
    super.layout()
    let left = round(36 * scale)
    if let slider {
      // Title and value on the first line, the slider across the row below.
      let top = round(8 * scale)
      let titleHeight = ceil(titleLabel.intrinsicContentSize.height)
      var right = bounds.width - round(10 * scale)
      if let valueLabel {
        let w = ceil(valueLabel.intrinsicContentSize.width) + 2
        right -= w
        valueLabel.frame = NSRect(x: right, y: top, width: w, height: titleHeight)
      }
      titleLabel.frame = NSRect(x: left, y: top, width: right - left - 8, height: titleHeight)
      let sh = slider.intrinsicContentSize.height
      slider.frame = NSRect(x: left, y: top + titleHeight + round(8 * scale), width: bounds.width - left - round(12 * scale), height: sh)
      let m = round(18 * scale)
      mark.frame = NSRect(x: round(10 * scale), y: top + (titleHeight - m) / 2, width: m, height: m)
      return
    }
    if let field {
      let h = round(26 * scale), th = ceil(titleLabel.intrinsicContentSize.height), tw = ceil(titleLabel.intrinsicContentSize.width) + 6, m = round(18 * scale)
      titleLabel.frame = NSRect(x: left, y: (bounds.height - th) / 2, width: tw, height: th)
      let x = left + tw + round(12 * scale)
      fieldBox.frame = NSRect(x: x, y: (bounds.height - h) / 2, width: bounds.width - x - round(8 * scale), height: h)
      let fh = min(h, ceil(field.intrinsicContentSize.height))
      field.frame = NSRect(x: x + round(6 * scale), y: (bounds.height - fh) / 2, width: fieldBox.frame.width - round(12 * scale), height: fh)
      mark.frame = NSRect(x: round(10 * scale), y: (bounds.height - m) / 2, width: m, height: m)
      return
    }
    // Right side: steppers, then the value to their left.
    var right = bounds.width - round(8 * scale)
    let bs = round(30 * scale)
    for b in stepButtons.reversed() {
      right -= bs
      b.frame = NSRect(x: right, y: (bounds.height - bs) / 2, width: bs, height: bs)
      right -= round(6 * scale)
    }
    if let valueLabel {
      let w = ceil(valueLabel.intrinsicContentSize.width) + 2
      let h = ceil(valueLabel.intrinsicContentSize.height)
      right -= w
      valueLabel.frame = NSRect(x: right, y: (bounds.height - h) / 2, width: w, height: h)
      right -= round(10 * scale)
    }
    let width = right - left
    let titleHeight = ceil(titleLabel.intrinsicContentSize.height)
    if let detailLabel {
      let detailHeight = ceil(detailLabel.intrinsicContentSize.height)
      let total = titleHeight + detailHeight + 1
      let top = (bounds.height - total) / 2
      titleLabel.frame = NSRect(x: left, y: top, width: width, height: titleHeight)
      detailLabel.frame = NSRect(x: left, y: top + titleHeight + 1, width: width, height: detailHeight)
    } else {
      titleLabel.frame = NSRect(x: left, y: (bounds.height - titleHeight) / 2, width: width, height: titleHeight)
    }
    let m = round(18 * scale)
    mark.frame = NSRect(x: round(10 * scale), y: (bounds.height - m) / 2, width: m, height: m)
  }

  override func updateTrackingAreas() {
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                   owner: self, userInfo: nil))
  }

  private func highlight(_ alpha: CGFloat, duration: CFTimeInterval) {
    NSAnimationContext.runAnimationGroup { context in
      context.duration = duration
      context.allowsImplicitAnimation = true
      let rest = item.checked ? ISASkin.chosen.withAlphaComponent(0.75) : ISASkin.accent.withAlphaComponent(0)
      layer?.backgroundColor = (alpha > 0 ? ISASkin.accent.withAlphaComponent(alpha * 1.5) : rest).cgColor
    }
  }

  override func mouseEntered(with event: NSEvent) { if item.stepper == nil, item.slider == nil, item.field == nil { highlight(0.12, duration: 0.08) } }
  override func mouseExited(with event: NSEvent) { highlight(0, duration: 0.18) }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    guard item.stepper == nil, item.slider == nil, item.field == nil else { return }
    if item.recordKey != nil {
      highlight(0.2, duration: 0.05)
      startRecording()
      return
    }
    highlight(0.2, duration: 0.05)
    while let e = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
      let inside = bounds.contains(convert(e.locationInWindow, from: nil))
      if e.type == .leftMouseUp {
        highlight(inside ? 0.12 : 0, duration: 0.1)
        if inside { onPick(self) }
        return
      }
      highlight(inside ? 0.2 : 0, duration: 0.05)
    }
  }
}

// MARK: - − / + button

final class ISAStepButton: NSView {
  private let action: () -> Void
  private let image: NSImageView

  init(symbol: String, name: String? = nil, scale: CGFloat, action: @escaping () -> Void) {
    self.action = action
    let config = NSImage.SymbolConfiguration(pointSize: round((name == nil ? 12 : 15) * scale), weight: .bold)
    image = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: symbol)?.withSymbolConfiguration(config) ?? NSImage())
    image.contentTintColor = .white
    super.init(frame: .zero)
    wantsLayer = true
    layer?.backgroundColor = NSColor(white: 1, alpha: 0.14).cgColor
    addSubview(image)
    setAccessibilityRole(.button)
    setAccessibilityLabel(name ?? (symbol == "plus" ? "More" : "Less"))
    toolTip = name
  }

  required init?(coder: NSCoder) { fatalError() }

  override func layout() {
    super.layout()
    layer?.cornerRadius = bounds.height / 2
    let s = image.intrinsicContentSize
    image.frame = NSRect(x: (bounds.width - s.width) / 2, y: (bounds.height - s.height) / 2, width: s.width, height: s.height)
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  private func tint(_ alpha: CGFloat) {
    NSAnimationContext.runAnimationGroup { c in
      c.duration = 0.08
      c.allowsImplicitAnimation = true
      layer?.backgroundColor = NSColor(white: 1, alpha: alpha).cgColor
    }
  }

  override func mouseDown(with event: NSEvent) {
    tint(0.32)
    while let e = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
      let inside = bounds.contains(convert(e.locationInWindow, from: nil))
      if e.type == .leftMouseUp {
        tint(0.14)
        if inside { action() }
        return
      }
      tint(inside ? 0.32 : 0.14)
    }
  }
}
