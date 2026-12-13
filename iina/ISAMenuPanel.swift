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

final class ISAMenuPanel: NSView {

  struct Item {
    var title: String
    var detail: String? = nil
    var checked = false
    var symbol: String? = nil
    /// Keep the panel open after this item is picked.
    var staysOpen = false
    var action: () -> Void
  }

  struct Section {
    var title: String? = nil
    var items: [Item]
  }

  /// The button that opened the panel (a click on it again closes the panel).
  weak var anchor: NSView?
  var onClose: (() -> Void)?

  private let effect = NSVisualEffectView()
  private let scroll = NSScrollView()
  private let content = ISAFlippedView()
  private let heading = NSTextField(labelWithString: "")
  private let scale: CGFloat
  private var monitor: Any?
  private(set) var isClosing = false

  init(title: String, sections: [Section], scale: CGFloat) {
    self.scale = scale
    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    layer?.shadowColor = NSColor.black.cgColor
    layer?.shadowOpacity = 0.55
    layer?.shadowRadius = 18 * scale
    layer?.shadowOffset = CGSize(width: 0, height: -6 * scale)

    effect.material = .hudWindow
    effect.blendingMode = .withinWindow
    effect.state = .active
    effect.appearance = NSAppearance(named: .darkAqua)
    effect.wantsLayer = true
    effect.layer?.cornerRadius = 14 * scale
    effect.layer?.masksToBounds = true
    effect.layer?.borderWidth = 1
    effect.layer?.borderColor = NSColor(white: 1, alpha: 0.12).cgColor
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
        line.fillColor = NSColor(white: 1, alpha: 0.12)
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
        let row = ISAMenuRow(item: item, scale: scale) { [weak self] row in self?.picked(row) }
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
    if !row.item.staysOpen { close() }
  }

  // MARK: Placement

  /// Show above `button`, inside `host` (the window's content view), staying clear of `floor`
  /// (the top of the control bar, in `host` coordinates).
  func show(in host: NSView, above button: NSView, floor: CGFloat) {
    anchor = button
    let headingHeight = round(44 * scale)
    let maxHeight = max(round(140 * scale), host.bounds.height - floor - round(56 * scale))
    let height = min(maxHeight, headingHeight + contentHeight + pad)
    let width = naturalWidth
    let buttonRect = button.convert(button.bounds, to: host)
    let margin = round(12 * scale)
    let x = min(max(margin, buttonRect.midX - width / 2), host.bounds.width - width - margin)
    frame = NSRect(x: x, y: floor + round(6 * scale), width: width, height: height)
    effect.frame = bounds
    heading.frame = NSRect(x: round(18 * scale), y: height - headingHeight + round(12 * scale),
                           width: width - round(36 * scale), height: round(22 * scale))
    scroll.frame = NSRect(x: 0, y: pad / 2, width: width, height: height - headingHeight - pad / 2)
    content.frame = NSRect(x: 0, y: 0, width: width, height: max(contentHeight, scroll.frame.height))
    for view in content.subviews { view.frame.size.width = width - 2 * pad - (view is NSBox ? 8 * scale : 0) }
    host.addSubview(self, positioned: .above, relativeTo: nil)
    // Bring the checked row into view.
    if let checked = rows.first(where: { $0.item.checked }) {
      content.scrollToVisible(checked.frame.insetBy(dx: 0, dy: -20 * scale))
    }
    appear(from: buttonRect.midX - x)
    installMonitor()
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
    isClosing = true
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
    onClose?()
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
        if event.keyCode == 53 { self.close(); return nil }   // Esc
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
  override func mouseDown(with event: NSEvent) {}
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }
}

final class ISAFlippedView: NSView {
  override var isFlipped: Bool { true }
}

// MARK: - Row

final class ISAMenuRow: NSView {
  let item: ISAMenuPanel.Item
  private let scale: CGFloat
  private let onPick: (ISAMenuRow) -> Void
  private let titleLabel: NSTextField
  private let detailLabel: NSTextField?
  private let mark = NSImageView()

  var preferredHeight: CGFloat { round((detailLabel == nil ? 36 : 50) * scale) }
  var preferredWidth: CGFloat {
    let text = max(titleLabel.intrinsicContentSize.width, detailLabel?.intrinsicContentSize.width ?? 0)
    return ceil(text) + round(58 * scale)
  }

  init(item: ISAMenuPanel.Item, scale: CGFloat, onPick: @escaping (ISAMenuRow) -> Void) {
    self.item = item
    self.scale = scale
    self.onPick = onPick
    titleLabel = NSTextField(labelWithString: item.title)
    titleLabel.font = .systemFont(ofSize: round(14 * scale), weight: item.checked ? .semibold : .regular)
    titleLabel.textColor = .white
    titleLabel.lineBreakMode = .byTruncatingTail
    if let detail = item.detail, !detail.isEmpty {
      let label = NSTextField(labelWithString: detail)
      label.font = .systemFont(ofSize: round(11.5 * scale))
      label.textColor = NSColor(white: 1, alpha: 0.55)
      label.lineBreakMode = .byTruncatingTail
      detailLabel = label
    } else {
      detailLabel = nil
    }
    super.init(frame: .zero)
    wantsLayer = true
    layer?.cornerRadius = 8 * scale
    addSubview(titleLabel)
    if let detailLabel { addSubview(detailLabel) }
    let symbol = item.checked ? "checkmark" : item.symbol
    if let symbol {
      let config = NSImage.SymbolConfiguration(pointSize: round(13 * scale), weight: item.checked ? .bold : .regular)
      mark.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(config)
      mark.contentTintColor = item.checked ? ISAControlBar.accentHot : NSColor(white: 1, alpha: 0.75)
      addSubview(mark)
    }
    toolTip = [item.title, item.detail].compactMap { $0 }.joined(separator: "\n")
    setAccessibilityRole(.menuItem)
    setAccessibilityLabel(item.title)
  }

  required init?(coder: NSCoder) { fatalError() }

  override var isFlipped: Bool { true }

  override func layout() {
    super.layout()
    let left = round(36 * scale)
    let width = bounds.width - left - round(12 * scale)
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
      layer?.backgroundColor = NSColor(white: 1, alpha: alpha).cgColor
    }
  }

  override func mouseEntered(with event: NSEvent) { highlight(0.12, duration: 0.08) }
  override func mouseExited(with event: NSEvent) { highlight(0, duration: 0.18) }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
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
