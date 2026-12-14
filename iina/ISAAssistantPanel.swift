//
//  ISAAssistantPanel.swift
//  ISA Player
//
//  The assistant's panel (Beta): a dark translucent column on the right of the picture in the
//  style of the control bar's panels, sized with the bar. Header, "Watching: <title> · <time>",
//  the chat (streamed answers with source links and the frame that was sent), suggestion chips and
//  the question field; the gear shows the settings (provider, keys, model, extra lookups).
//
//  Typing in its fields never reaches the player's key bindings (see MainWindow), clicks inside it
//  never reach the picture, and it stays open when the controls fade.
//

import Cocoa

final class ISAAssistantPanel: NSView, NSTextFieldDelegate, NSTextViewDelegate {
  unowned let bar: ISAControlBar
  private var assistant: ISAAssistant { bar.mainWindow.player.isaAssistant }
  private(set) var scale: CGFloat

  private let effect = NSVisualEffectView()
  private let icon = NSImageView()
  private let heading = NSTextField(labelWithString: "Assistant")
  private let gearButton = ISAPanelIconButton(symbol: "gearshape", tip: "Assistant settings")
  private let clearButton = ISAPanelIconButton(symbol: "trash", tip: "Clear this chat")
  private let closeButton = ISAPanelIconButton(symbol: "xmark", tip: "Close (Esc)")
  private let watching = NSButton(title: "", target: nil, action: nil)
  private let titleField = NSTextField()
  private let chatScroll = NSScrollView()
  private let chatView = NSTextView()
  private var chips: [NSButton] = []
  private let inputBack = NSView()
  let input = NSTextField()
  private let frameButton = ISAPanelIconButton(symbol: "photo", tip: "Send the current frame with the question")
  private let sendButton = ISAPanelIconButton(symbol: "arrow.up.circle.fill", tip: "Ask (Return)")
  let settings: ISAAssistantSettingsView
  private var showingSettings = false
  private var timer: Timer?
  private var clickMonitor: Any?
  private var attachFrame = false { didSet { frameButton.isOn = attachFrame } }
  private var pendingRender = false

  init(bar: ISAControlBar) {
    self.bar = bar
    self.scale = bar.scale
    settings = ISAAssistantSettingsView(scale: bar.scale)
    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    layer?.shadowColor = NSColor.black.cgColor
    layer?.shadowOpacity = 0.55
    layer?.shadowRadius = 18
    layer?.shadowOffset = CGSize(width: 0, height: -6)
    appearance = NSAppearance(named: .darkAqua)

    effect.material = .hudWindow
    effect.blendingMode = .withinWindow
    effect.state = .active
    effect.wantsLayer = true
    effect.layer?.masksToBounds = true
    effect.layer?.borderWidth = 1
    effect.layer?.borderColor = NSColor(white: 1, alpha: 0.12).cgColor
    addSubview(effect)

    icon.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: nil)
    icon.contentTintColor = ISAControlBar.accentHot
    heading.textColor = .white
    for v in [icon, heading, gearButton, clearButton, closeButton] as [NSView] { effect.addSubview(v) }
    gearButton.onClick = { [weak self] in self?.toggleSettings() }
    clearButton.onClick = { [weak self] in self?.assistant.clear() }
    closeButton.onClick = { [weak self] in self?.bar.closeAssistant() }

    watching.isBordered = false
    watching.alignment = .left
    watching.target = self
    watching.action = #selector(editTitle)
    watching.toolTip = "Click to correct the title (remembered for this file)"
    (watching.cell as? NSButtonCell)?.lineBreakMode = .byTruncatingTail
    effect.addSubview(watching)
    titleField.isHidden = true
    titleField.delegate = self
    titleField.placeholderString = "Title (e.g. The Raja Saab 2026, or Suits S04E06)"
    titleField.focusRingType = .none
    effect.addSubview(titleField)

    chatView.isEditable = false
    chatView.isSelectable = true
    chatView.drawsBackground = false
    chatView.textContainerInset = NSSize(width: 4, height: 6)
    chatView.isAutomaticLinkDetectionEnabled = false
    chatView.delegate = self
    chatView.linkTextAttributes = [.foregroundColor: NSColor(srgbRed: 1, green: 0.62, blue: 0.45, alpha: 1),
                                   .cursor: NSCursor.pointingHand]
    chatView.isVerticallyResizable = true
    chatView.autoresizingMask = [.width]
    chatView.textContainer?.widthTracksTextView = true
    chatScroll.documentView = chatView
    chatScroll.drawsBackground = false
    chatScroll.hasVerticalScroller = true
    chatScroll.scrollerStyle = .overlay
    chatScroll.autohidesScrollers = true
    chatScroll.borderType = .noBorder
    effect.addSubview(chatScroll)

    settings.isHidden = true
    settings.onChange = { [weak self] in self?.render() }
    effect.addSubview(settings)

    for (i, title) in ISAAssistant.chips.enumerated() {
      let chip = NSButton(title: title, target: self, action: #selector(chipClicked(_:)))
      chip.tag = i
      chip.isBordered = false
      chip.wantsLayer = true
      chip.layer?.backgroundColor = NSColor(white: 1, alpha: 0.12).cgColor
      chip.contentTintColor = .white
      chips.append(chip)
      effect.addSubview(chip)
    }

    inputBack.wantsLayer = true
    inputBack.layer?.backgroundColor = NSColor(white: 1, alpha: 0.10).cgColor
    inputBack.layer?.borderWidth = 1
    inputBack.layer?.borderColor = NSColor(white: 1, alpha: 0.14).cgColor
    effect.addSubview(inputBack)
    input.isBordered = false
    input.drawsBackground = false
    input.focusRingType = .none
    input.textColor = .white
    input.placeholderString = "Ask about this video…"
    input.delegate = self
    input.cell?.isScrollable = true
    input.cell?.wraps = false
    effect.addSubview(input)
    frameButton.onClick = { [weak self] in self?.attachFrame.toggle() }
    sendButton.onClick = { [weak self] in self?.sendOrStop() }
    sendButton.tint = ISAControlBar.accentHot
    effect.addSubview(frameButton)
    effect.addSubview(sendButton)

    applyScale()
  }

  required init?(coder: NSCoder) { fatalError() }

  // MARK: Showing

  func show(in host: NSView) {
    host.addSubview(self, positioned: .above, relativeTo: nil)
    place()
    assistant.onChange = { [weak self] in self?.scheduleRender() }
    assistant.refreshFile()
    assistant.lookUpTMDBIfNeeded()
    if !ISAAssistantSettings.enabled { showingSettings = true }
    updateMode()
    render()
    timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.updateWatching() }
    clickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] event in
      // A click outside the panel gives the keys back to the player (Space pauses again).
      guard let self, event.window === self.window else { return event }
      if !self.bounds.contains(self.convert(event.locationInWindow, from: nil)),
         let fr = self.window?.firstResponder as? NSView, fr.isDescendant(of: self) {
        self.window?.makeFirstResponder(nil)
      }
      return event
    }
    layer?.opacity = 1
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = 0
    fade.toValue = 1
    fade.duration = 0.16
    layer?.add(fade, forKey: "isa.fade")
    window?.makeFirstResponder(ISAAssistantSettings.enabled ? input : nil)
  }

  func close() {
    timer?.invalidate()
    timer = nil
    if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
    clickMonitor = nil
    if assistant.onChange != nil { assistant.onChange = nil }
    if let fr = window?.firstResponder as? NSView, fr.isDescendant(of: self) { window?.makeFirstResponder(nil) }
    removeFromSuperview()
  }

  /// Right side of the picture, from near the top down to just above the control bar.
  func place() {
    guard let host = superview else { return }
    let newScale = bar.scale
    if newScale != scale { scale = newScale; settings.scale = newScale; applyScale() }
    let s = scale
    let margin = round(14 * s)
    let floor = bar.frame.maxY + round(4 * s)
    let top = host.bounds.height - round(40 * s)
    let width = min(round(400 * s), max(260, host.bounds.width * 0.42))
    frame = NSRect(x: host.bounds.width - width - margin, y: floor, width: width, height: max(200, top - floor))
    needsLayout = true
  }

  private func applyScale() {
    let s = scale
    effect.layer?.cornerRadius = 14 * s
    heading.font = .systemFont(ofSize: round(15 * s), weight: .semibold)
    icon.symbolConfiguration = .init(pointSize: round(15 * s), weight: .semibold)
    for b in [gearButton, clearButton, closeButton, frameButton] { b.iconSize = round(14 * s) }
    sendButton.iconSize = round(22 * s)
    watching.font = .systemFont(ofSize: round(12 * s))
    titleField.font = .systemFont(ofSize: round(12.5 * s))
    input.font = .systemFont(ofSize: round(13.5 * s))
    for chip in chips {
      chip.font = .systemFont(ofSize: round(11.5 * s), weight: .medium)
      chip.attributedTitle = NSAttributedString(string: chip.title, attributes: [
        .font: NSFont.systemFont(ofSize: round(11.5 * s), weight: .medium), .foregroundColor: NSColor(white: 1, alpha: 0.9)])
      chip.layer?.cornerRadius = round(11 * s)
    }
    inputBack.layer?.cornerRadius = round(16 * s)
    render()
  }

  override func layout() {
    super.layout()
    let s = scale
    effect.frame = bounds
    let w = bounds.width, h = bounds.height
    let pad = round(14 * s)
    // Header.
    let headerH = round(44 * s)
    let iconSize = round(20 * s)
    icon.frame = NSRect(x: pad, y: h - headerH + (headerH - iconSize) / 2, width: iconSize, height: iconSize)
    let headH = ceil(heading.intrinsicContentSize.height)
    heading.frame = NSRect(x: pad + iconSize + round(6 * s), y: h - headerH + (headerH - headH) / 2, width: 160 * s, height: headH)
    let b = round(28 * s)
    var x = w - pad - b + round(4 * s)
    for button in [closeButton, gearButton, clearButton] {
      button.frame = NSRect(x: x, y: h - headerH + (headerH - b) / 2, width: b, height: b)
      x -= b + round(2 * s)
    }
    // Watching line.
    let lineH = round(20 * s)
    let lineY = h - headerH - lineH + round(2 * s)
    watching.frame = NSRect(x: pad, y: lineY, width: w - 2 * pad, height: lineH)
    titleField.frame = NSRect(x: pad, y: lineY - 2, width: w - 2 * pad, height: lineH + 4)

    // Input row.
    let inputH = round(36 * s)
    let bottom = pad
    inputBack.frame = NSRect(x: pad, y: bottom, width: w - 2 * pad, height: inputH)
    let ib = round(30 * s)
    frameButton.frame = NSRect(x: pad + round(4 * s), y: bottom + (inputH - ib) / 2, width: ib, height: ib)
    sendButton.frame = NSRect(x: w - pad - ib - round(3 * s), y: bottom + (inputH - ib) / 2, width: ib, height: ib)
    let fieldH = ceil(input.intrinsicContentSize.height)
    input.frame = NSRect(x: frameButton.frame.maxX + round(4 * s), y: bottom + (inputH - fieldH) / 2,
                         width: sendButton.frame.minX - frameButton.frame.maxX - round(8 * s), height: fieldH)

    // Chips, wrapped.
    var chipTop = bottom + inputH + round(8 * s)
    let chipH = round(22 * s)
    let gap = round(6 * s)
    var rows: [[NSButton]] = [[]]
    var rowWidth: CGFloat = 0
    for chip in chips {
      let cw = ceil(chip.attributedTitle.size().width) + round(20 * s)
      chip.frame.size = NSSize(width: cw, height: chipH)
      if rowWidth + cw > w - 2 * pad, !(rows.last?.isEmpty ?? true) { rows.append([]); rowWidth = 0 }
      rows[rows.count - 1].append(chip)
      rowWidth += cw + gap
    }
    for row in rows.reversed() {
      var cx = pad
      for chip in row { chip.frame.origin = NSPoint(x: cx, y: chipTop); cx += chip.frame.width + gap }
      chipTop += chipH + gap
    }
    let bodyBottom = showingSettings ? bottom : chipTop + round(2 * s)
    let bodyTop = lineY - round(6 * s)
    chatScroll.frame = NSRect(x: pad - round(4 * s), y: bodyBottom, width: w - 2 * pad + round(8 * s), height: max(40, bodyTop - bodyBottom))
    settings.frame = NSRect(x: 0, y: bottom, width: w, height: max(40, bodyTop - bottom))
    chatView.frame.size.width = chatScroll.contentSize.width
  }

  // MARK: Mode

  private func toggleSettings() {
    showingSettings.toggle()
    if !showingSettings && !ISAAssistantSettings.enabled { showingSettings = true }
    updateMode()
  }

  func showSettings(_ on: Bool) {
    showingSettings = on
    updateMode()
  }

  private func updateMode() {
    gearButton.isOn = showingSettings
    settings.isHidden = !showingSettings
    if showingSettings { settings.reload() }
    for v in [chatScroll, inputBack, input, frameButton, sendButton] as [NSView] { v.isHidden = showingSettings }
    chips.forEach { $0.isHidden = showingSettings }
    needsLayout = true
    if !showingSettings { window?.makeFirstResponder(input) }
  }

  // MARK: Actions

  @objc private func chipClicked(_ sender: NSButton) {
    let q = ISAAssistant.chips[sender.tag]
    assistant.ask(q, attachFrame: sender.tag <= 1 || attachFrame)
  }

  private func sendOrStop() {
    if assistant.isBusy { assistant.stop(); return }
    let q = input.stringValue
    guard !q.trimmingCharacters(in: .whitespaces).isEmpty else { return }
    input.stringValue = ""
    assistant.ask(q, attachFrame: attachFrame)
    attachFrame = false
  }

  func ask(_ q: String) {
    assistant.ask(q, attachFrame: attachFrame)
  }

  @objc private func editTitle() {
    titleField.stringValue = ISAAssistantSettings.titleOverride(for: assistant.fileKey) ?? assistant.name.display
    titleField.isHidden = false
    watching.isHidden = true
    window?.makeFirstResponder(titleField)
  }

  private func endTitleEdit(save: Bool) {
    if save { assistant.setTitle(titleField.stringValue.trimmingCharacters(in: .whitespaces)) }
    titleField.isHidden = true
    watching.isHidden = false
    window?.makeFirstResponder(input)
    updateWatching()
  }

  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    if control === titleField {
      if selector == #selector(insertNewline(_:)) { endTitleEdit(save: true); return true }
      if selector == #selector(cancelOperation(_:)) { endTitleEdit(save: false); return true }
      return false
    }
    if control === input {
      if selector == #selector(insertNewline(_:)) { sendOrStop(); return true }
      if selector == #selector(cancelOperation(_:)) {
        if input.stringValue.isEmpty { bar.closeAssistant() } else { input.stringValue = "" }
        return true
      }
    }
    return false
  }

  func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
    let url = (link as? URL) ?? (link as? String).flatMap(URL.init(string:))
    guard let url, ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return true }
    NSWorkspace.shared.open(url)
    return true
  }

  // MARK: Rendering

  private func updateWatching() {
    let p = bar.mainWindow.player
    let pos = VideoTime(p.info.videoPosition?.second ?? 0).stringRepresentation
    var title = assistant.name.display
    if let t = assistant.tmdb, ISAAssistantSettings.titleOverride(for: assistant.fileKey) == nil {
      title = t.title + (t.year.map { " (\($0))" } ?? "")
      if let n = assistant.name.season, let e = assistant.name.episode { title += String(format: " · S%02dE%02d", n, e) }
    }
    let s = scale
    let text = NSMutableAttributedString(string: "Watching: ", attributes: [
      .font: NSFont.systemFont(ofSize: round(12 * s)), .foregroundColor: NSColor(white: 1, alpha: 0.5)])
    text.append(NSAttributedString(string: title, attributes: [
      .font: NSFont.systemFont(ofSize: round(12 * s), weight: .medium), .foregroundColor: NSColor(white: 1, alpha: 0.88)]))
    text.append(NSAttributedString(string: " · \(pos)", attributes: [
      .font: NSFont.monospacedDigitSystemFont(ofSize: round(12 * s), weight: .regular), .foregroundColor: NSColor(white: 1, alpha: 0.5)]))
    let para = NSMutableParagraphStyle()
    para.lineBreakMode = .byTruncatingTail
    text.addAttribute(.paragraphStyle, value: para, range: NSRange(location: 0, length: text.length))
    watching.attributedTitle = text
  }

  private func scheduleRender() {
    guard !pendingRender else { return }
    pendingRender = true
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
      self?.pendingRender = false
      self?.render()
    }
  }

  func render() {
    updateWatching()
    sendButton.symbol = assistant.isBusy ? "stop.circle.fill" : "arrow.up.circle.fill"
    sendButton.toolTip = assistant.isBusy ? "Stop" : "Ask (Return)"
    guard !showingSettings || chatView.string.isEmpty else { return }
    let clip = chatScroll.contentView
    let atBottom = clip.bounds.maxY >= chatView.frame.height - 30
    chatView.textStorage?.setAttributedString(ISAAssistantChatRenderer(scale: scale, width: chatScroll.contentSize.width)
      .render(assistant.messages, empty: emptyText()))
    chatView.sizeToFit()
    if atBottom { chatView.scrollToEndOfDocument(nil) }
  }

  private func emptyText() -> String {
    let p = ISAAssistantSettings.provider
    if !ISAAssistantSettings.enabled { return "The assistant is off. Turn it on in settings (gear icon)." }
    if !ISAAssistantKeychain.usable(ISAAssistantKeychain.account(for: p)) {
      return "Add your \(p.displayName) API key in settings (gear icon) to start. Nothing is sent until you ask a question."
    }
    return "Ask anything about this video – the story so far, who someone is, a song, a place. Pause on a frame and ask who is in it. Answers search the web and come from \(p.displayName) (\(ISAAssistantSettings.model(for: p)))."
  }

  // Clicks and scrolls inside the panel stay inside it.
  override func mouseDown(with event: NSEvent) {}
  override func rightMouseDown(with event: NSEvent) {}
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }
}

// MARK: - Chat as attributed text

struct ISAAssistantChatRenderer {
  let scale: CGFloat
  let width: CGFloat

  private var body: NSFont { .systemFont(ofSize: round(13.5 * scale)) }
  private var small: NSFont { .systemFont(ofSize: round(11.5 * scale)) }

  func render(_ messages: [ISAAssistantMessage], empty: String) -> NSAttributedString {
    let out = NSMutableAttributedString()
    if messages.isEmpty {
      out.append(text(empty, font: body, color: NSColor(white: 1, alpha: 0.55), spacing: 4))
      return out
    }
    for (i, m) in messages.enumerated() {
      if i > 0 { out.append(text("\n", font: .systemFont(ofSize: round(8 * scale)), color: .clear)) }
      switch m.role {
      case .user: renderUser(m, into: out)
      case .assistant, .notice: renderAssistant(m, into: out)
      }
    }
    return out
  }

  private func paragraph(alignment: NSTextAlignment = .left, spacing: CGFloat = 3, indent: CGFloat = 0) -> NSParagraphStyle {
    let p = NSMutableParagraphStyle()
    p.alignment = alignment
    p.paragraphSpacing = spacing * scale
    p.lineSpacing = 1.5 * scale
    p.headIndent = indent
    p.firstLineHeadIndent = 0
    return p
  }

  private func text(_ s: String, font: NSFont, color: NSColor, alignment: NSTextAlignment = .left, spacing: CGFloat = 3,
                    extra: [NSAttributedString.Key: Any] = [:]) -> NSAttributedString {
    var attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color,
                                                .paragraphStyle: paragraph(alignment: alignment, spacing: spacing)]
    for (k, v) in extra { attrs[k] = v }
    return NSAttributedString(string: s, attributes: attrs)
  }

  private func renderUser(_ m: ISAAssistantMessage, into out: NSMutableAttributedString) {
    if let thumb = m.thumbnail {
      let attachment = NSTextAttachment()
      let w = min(round(180 * scale), width * 0.6)
      let h = round(w * thumb.size.height / max(1, thumb.size.width))
      let image = NSImage(size: NSSize(width: w, height: h), flipped: false) { rect in
        let path = NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6)
        path.addClip()
        thumb.draw(in: rect)
        return true
      }
      attachment.image = image
      attachment.bounds = NSRect(x: 0, y: 0, width: w, height: h)
      let a = NSMutableAttributedString(attachment: attachment)
      a.addAttribute(.paragraphStyle, value: paragraph(alignment: .right, spacing: 1), range: NSRange(location: 0, length: a.length))
      out.append(a)
      let t = m.frameTime.map { "frame sent · \(VideoTime($0).stringRepresentation)" } ?? "frame sent"
      out.append(text("\n" + t + "\n", font: small, color: NSColor(white: 1, alpha: 0.45), alignment: .right, spacing: 2))
    }
    out.append(text(m.text + "\n", font: .systemFont(ofSize: round(13.5 * scale), weight: .semibold),
                    color: .white, alignment: .right, spacing: 2))
    if let note = m.note {
      out.append(text(note + "\n", font: small, color: NSColor(white: 1, alpha: 0.5), alignment: .right))
    }
  }

  private func renderAssistant(_ m: ISAAssistantMessage, into out: NSMutableAttributedString) {
    if !m.text.isEmpty {
      out.append(ISAMarkdown.render(m.text.trimmingCharacters(in: .whitespacesAndNewlines), font: body,
                                    color: NSColor(white: 1, alpha: 0.92), paragraph: paragraph(spacing: 5)))
      out.append(text("\n", font: body, color: .white))
    }
    if let status = m.status, m.streaming {
      out.append(text(status + "\n", font: NSFontManager.shared.convert(small, toHaveTrait: .italicFontMask),
                      color: NSColor(white: 1, alpha: 0.55)))
    }
    if let error = m.error {
      out.append(text("⚠︎ " + error + "\n", font: small, color: NSColor(srgbRed: 1, green: 0.55, blue: 0.5, alpha: 1)))
    }
    if let note = m.note {
      out.append(text(note + "\n", font: small, color: NSColor(white: 1, alpha: 0.6)))
    }
    // Lookup evidence when the model didn't name anyone (or failed).
    if let lookup = m.lookup, m.note?.contains("image search found") == true {
      if !lookup.bestGuesses.isEmpty {
        out.append(text("Best guess: " + lookup.bestGuesses.joined(separator: ", ") + "\n", font: small, color: NSColor(white: 1, alpha: 0.8)))
      }
      if !lookup.entities.isEmpty {
        out.append(text("Matches: " + lookup.entities.prefix(8).map { $0.0 }.joined(separator: ", ") + "\n", font: small,
                        color: NSColor(white: 1, alpha: 0.8)))
      }
      for page in lookup.pages.prefix(6) { out.append(link(page, prefix: "• ")) }
    }
    if !m.sources.isEmpty && !m.streaming || m.sources.count > 0 && !m.text.isEmpty {
      out.append(text("Sources\n", font: .systemFont(ofSize: round(10.5 * scale), weight: .semibold),
                      color: NSColor(white: 1, alpha: 0.45), spacing: 1))
      for (i, s) in m.sources.prefix(8).enumerated() { out.append(link(s, prefix: "\(i + 1). ")) }
    }
    if !m.suggestions.isEmpty {
      out.append(text("Google Search suggestions\n", font: .systemFont(ofSize: round(10.5 * scale), weight: .semibold),
                      color: NSColor(white: 1, alpha: 0.45), spacing: 1))
      for q in m.suggestions.prefix(5) {
        let url = "https://www.google.com/search?q=" + (q.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? q)
        out.append(link(.init(url: url, title: q), prefix: "🔍 "))
      }
    }
    if let p = m.provider, !m.streaming, !m.text.isEmpty {
      out.append(text(p + "\n", font: .systemFont(ofSize: round(10 * scale)), color: NSColor(white: 1, alpha: 0.3)))
    }
  }

  private func link(_ s: ISAAssistantSource, prefix: String) -> NSAttributedString {
    let host = URL(string: s.url)?.host?.replacingOccurrences(of: "www.", with: "") ?? s.url
    var title = (s.title?.isEmpty == false ? s.title! : host)
    if title.count > 70 { title = String(title.prefix(68)) + "…" }
    let a = NSMutableAttributedString(string: prefix, attributes: [.font: small, .foregroundColor: NSColor(white: 1, alpha: 0.5),
                                                                    .paragraphStyle: paragraph(spacing: 1)])
    if let url = URL(string: s.url) {
      a.append(NSAttributedString(string: title, attributes: [.font: small, .link: url, .paragraphStyle: paragraph(spacing: 1),
                                                              .toolTip: s.url]))
    } else {
      a.append(NSAttributedString(string: title, attributes: [.font: small, .foregroundColor: NSColor.white]))
    }
    if title != host {
      a.append(NSAttributedString(string: " – " + host, attributes: [.font: small, .foregroundColor: NSColor(white: 1, alpha: 0.4),
                                                                     .paragraphStyle: paragraph(spacing: 1)]))
    }
    a.append(NSAttributedString(string: "\n", attributes: [.font: small, .paragraphStyle: paragraph(spacing: 1)]))
    return a
  }
}

/// Just enough Markdown for chat answers: **bold**, *italic*, `code`, [links](url), headings and
/// bullet lists. Uses Foundation's inline parser per line.
enum ISAMarkdown {
  static func render(_ source: String, font: NSFont, color: NSColor, paragraph: NSParagraphStyle) -> NSAttributedString {
    let out = NSMutableAttributedString()
    let lines = source.components(separatedBy: "\n")
    for (i, raw) in lines.enumerated() {
      var line = raw
      var lineFont = font
      let para = (paragraph.mutableCopy() as! NSMutableParagraphStyle)
      if let r = line.range(of: #"^#{1,6}\s+"#, options: .regularExpression) {
        line.removeSubrange(r)
        lineFont = NSFont.systemFont(ofSize: font.pointSize, weight: .semibold)
      } else if let r = line.range(of: #"^\s*[-*•]\s+"#, options: .regularExpression) {
        line.replaceSubrange(r, with: "•\t")
        para.tabStops = [NSTextTab(textAlignment: .left, location: font.pointSize * 1.1)]
        para.headIndent = font.pointSize * 1.1
      } else if let r = line.range(of: #"^\s*\d+[.)]\s+"#, options: .regularExpression) {
        let number = line[r].trimmingCharacters(in: .whitespaces)
        line.replaceSubrange(r, with: number + "\t")
        para.tabStops = [NSTextTab(textAlignment: .left, location: font.pointSize * 1.5)]
        para.headIndent = font.pointSize * 1.5
      }
      let parsed = (try? AttributedString(markdown: line, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
        ?? AttributedString(line)
      for run in parsed.runs {
        let piece = String(parsed[run.range].characters)
        var f = lineFont
        if let intent = run.inlinePresentationIntent {
          if intent.contains(.stronglyEmphasized) { f = NSFontManager.shared.convert(f, toHaveTrait: .boldFontMask) }
          if intent.contains(.emphasized) { f = NSFontManager.shared.convert(f, toHaveTrait: .italicFontMask) }
          if intent.contains(.code) { f = .monospacedSystemFont(ofSize: font.pointSize * 0.92, weight: .regular) }
        }
        var attrs: [NSAttributedString.Key: Any] = [.font: f, .foregroundColor: color, .paragraphStyle: para]
        if let link = run.link, ["http", "https"].contains(link.scheme?.lowercased() ?? "") { attrs[.link] = link }
        out.append(NSAttributedString(string: piece, attributes: attrs))
      }
      if i < lines.count - 1 {
        out.append(NSAttributedString(string: "\n", attributes: [.font: font, .paragraphStyle: para]))
      }
    }
    return out
  }
}

// MARK: - Small icon button

final class ISAPanelIconButton: NSView {
  var symbol: String { didSet { if symbol != oldValue { updateImage() } } }
  var iconSize: CGFloat = 14 { didSet { updateImage() } }
  var tint: NSColor = .white { didSet { updateImage() } }
  var isOn = false { didSet { updateBackground() } }
  var onClick: (() -> Void)?
  private let image = NSImageView()
  private var hovering = false { didSet { updateBackground() } }

  init(symbol: String, tip: String) {
    self.symbol = symbol
    super.init(frame: .zero)
    wantsLayer = true
    toolTip = tip
    addSubview(image)
    setAccessibilityRole(.button)
    setAccessibilityLabel(tip)
    updateImage()
  }

  required init?(coder: NSCoder) { fatalError() }

  private func updateImage() {
    image.image = NSImage(systemSymbolName: symbol, accessibilityDescription: toolTip)?
      .withSymbolConfiguration(.init(pointSize: iconSize, weight: .medium))
    image.contentTintColor = tint
    needsLayout = true
  }

  private func updateBackground() {
    layer?.backgroundColor = NSColor(white: 1, alpha: isOn ? 0.22 : hovering ? 0.12 : 0).cgColor
  }

  override func layout() {
    super.layout()
    layer?.cornerRadius = bounds.height / 2
    let s = image.intrinsicContentSize
    image.frame = NSRect(x: (bounds.width - s.width) / 2, y: (bounds.height - s.height) / 2, width: s.width, height: s.height)
  }

  override func updateTrackingAreas() {
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
  }

  override func mouseEntered(with event: NSEvent) { hovering = true }
  override func mouseExited(with event: NSEvent) { hovering = false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    layer?.backgroundColor = NSColor(white: 1, alpha: 0.3).cgColor
    while let e = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
      if e.type == .leftMouseUp {
        updateBackground()
        if bounds.contains(convert(e.locationInWindow, from: nil)) { onClick?() }
        return
      }
    }
  }
}

// MARK: - Settings

final class ISAAssistantSettingsView: NSView, NSTextFieldDelegate {
  var scale: CGFloat { didSet { build() } }
  var onChange: (() -> Void)?
  private let scroll = NSScrollView()
  private let content = ISAFlippedView()
  private var providerPopup: NSPopUpButton!
  private var keyField: NSSecureTextField!
  private var keyStatus: NSTextField!
  private var modelPopup: NSPopUpButton!
  private var modelField: NSTextField!
  private var modelStatus: NSTextField!
  private var tmdbField: NSSecureTextField!
  private var tmdbStatus: NSTextField!
  private var visionField: NSSecureTextField!
  private var visionStatus: NSTextField!
  private var enabledSwitch: NSSwitch!
  private var modelTask: Task<Void, Never>?

  init(scale: CGFloat) {
    self.scale = scale
    super.init(frame: .zero)
    scroll.documentView = content
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.scrollerStyle = .overlay
    scroll.autohidesScrollers = true
    scroll.borderType = .noBorder
    addSubview(scroll)
    build()
  }

  required init?(coder: NSCoder) { fatalError() }

  override func layout() {
    super.layout()
    scroll.frame = bounds
    content.frame.size.width = bounds.width
    for v in content.subviews where v.autoresizingMask.contains(.width) {
      v.frame.size.width = bounds.width - v.frame.minX - round(14 * scale)
    }
  }

  func reload() { build() }

  private var y: CGFloat = 0
  private var pad: CGFloat { round(14 * scale) }

  private func label(_ s: String, size: CGFloat = 12, weight: NSFont.Weight = .regular, alpha: CGFloat = 0.9, wrap: Bool = false) -> NSTextField {
    let l = wrap ? NSTextField(wrappingLabelWithString: s) : NSTextField(labelWithString: s)
    l.font = .systemFont(ofSize: round(size * scale), weight: weight)
    l.textColor = NSColor(white: 1, alpha: alpha)
    return l
  }

  private func add(_ v: NSView, height: CGFloat, x: CGFloat? = nil, width: CGFloat? = nil, stretch: Bool = true, gap: CGFloat = 6) {
    let left = x ?? pad
    v.frame = NSRect(x: left, y: y, width: width ?? (bounds.width - left - pad), height: height)
    if stretch && width == nil { v.autoresizingMask = [.width] }
    content.addSubview(v)
    y += height + round(gap * scale)
  }

  private func section(_ title: String) {
    y += round(8 * scale)
    add(label(title.uppercased(), size: 10.5, weight: .semibold, alpha: 0.5), height: round(15 * scale), gap: 4)
  }

  private func wrapped(_ s: String, alpha: CGFloat = 0.55) {
    let l = label(s, size: 11, alpha: alpha, wrap: true)
    let w = max(100, bounds.width - 2 * pad)
    let h = ceil(l.attributedStringValue.boundingRect(with: NSSize(width: w, height: 2000), options: [.usesLineFragmentOrigin]).height) + 2
    add(l, height: h, gap: 6)
  }

  private func build() {
    content.subviews.forEach { $0.removeFromSuperview() }
    y = round(4 * scale)
    let rowH = round(26 * scale)
    let p = ISAAssistantSettings.provider

    section("Assistant")
    let onRow = NSView()
    enabledSwitch = NSSwitch()
    enabledSwitch.state = ISAAssistantSettings.enabled ? .on : .off
    enabledSwitch.target = self
    enabledSwitch.action = #selector(enabledChanged)
    enabledSwitch.frame = NSRect(x: 0, y: 0, width: 40, height: 22)
    let onLabel = label("Assistant on", size: 13)
    onLabel.frame = NSRect(x: 50, y: 2, width: 200, height: 18)
    onRow.addSubview(enabledSwitch)
    onRow.addSubview(onLabel)
    add(onRow, height: 24)

    section("Model provider")
    providerPopup = NSPopUpButton()
    for id in ISAAssistantProviderID.allCases { providerPopup.addItem(withTitle: id.displayName); providerPopup.lastItem?.representedObject = id.rawValue }
    providerPopup.selectItem(at: ISAAssistantProviderID.allCases.firstIndex(of: p) ?? 0)
    providerPopup.target = self
    providerPopup.action = #selector(providerChanged)
    add(providerPopup, height: rowH)

    (keyField, keyStatus) = keyRow(title: "\(p.displayName) API key", hint: p.keyHint,
                                   account: ISAAssistantKeychain.account(for: p), action: #selector(saveProviderKey))

    add(label("Model", size: 12, alpha: 0.75), height: round(16 * scale), gap: 3)
    modelPopup = NSPopUpButton()
    fillModels()
    modelPopup.target = self
    modelPopup.action = #selector(modelPicked)
    let refresh = NSButton(title: "Refresh list", target: self, action: #selector(refreshModels))
    refresh.bezelStyle = .rounded
    refresh.controlSize = .small
    let rw = round(96 * scale)
    let rowY = y
    add(modelPopup, height: rowH, width: max(100, bounds.width - 2 * pad - rw - 8))
    refresh.frame = NSRect(x: bounds.width - pad - rw, y: rowY, width: rw, height: rowH)
    refresh.autoresizingMask = [.minXMargin]
    content.addSubview(refresh)
    modelField = NSTextField()
    modelField.placeholderString = "Or type a model id (e.g. \(p.defaultModel))"
    modelField.stringValue = ""
    modelField.delegate = self
    modelField.target = self
    modelField.action = #selector(modelTyped)
    add(modelField, height: round(22 * scale), gap: 3)
    modelStatus = label("Using \(ISAAssistantSettings.model(for: p)).", size: 11, alpha: 0.55)
    add(modelStatus, height: round(15 * scale))
    if p == .anthropic {
      wrapped("Claude: web search is on; if a safety check declines, Anthropic's server-side fallback retries on another Claude model.")
    } else if p == .gemini {
      wrapped("Gemini answers use Google Search grounding; search suggestions are shown under the answer.")
    } else {
      wrapped("OpenAI answers use OpenAI's built-in web search.")
    }

    section("Extra lookups (optional)")
    (tmdbField, tmdbStatus) = keyRow(title: "TMDB key (title, plot and cast)", hint: "v3 API key or read access token",
                                     account: .tmdb, action: #selector(saveTMDBKey))
    (visionField, visionStatus) = keyRow(title: "Google Cloud Vision key (image search for “who is this”)",
                                         hint: "API key with Cloud Vision enabled", account: .vision, action: #selector(saveVisionKey))
    section("Privacy")
    wrapped("Nothing is sent until you ask. A question sends the title, position, nearby subtitles and, for questions about the picture, the current frame to the provider above. Keys stay in your Mac's Keychain. Chats are kept in memory only.")
    section("Credits")
    wrapped("This product uses the TMDB API but is not endorsed or certified by TMDB.", alpha: 0.5)
    y += pad
    content.frame = NSRect(x: 0, y: 0, width: bounds.width, height: max(y, bounds.height))
    needsLayout = true
  }

  private func keyRow(title: String, hint: String, account: ISAAssistantKeychain.Account, action: Selector) -> (NSSecureTextField, NSTextField) {
    add(label(title, size: 12, alpha: 0.75), height: round(16 * scale), gap: 3)
    let field = NSSecureTextField()
    let saved = ISAAssistantKeychain.has(account)
    field.placeholderString = saved ? "•••••••• saved – paste a new key to replace" : hint
    field.target = self
    field.action = action
    let save = NSButton(title: "Save", target: self, action: action)
    save.bezelStyle = .rounded
    save.controlSize = .small
    let sw = round(60 * scale)
    let rowY = y
    add(field, height: round(22 * scale), width: max(100, bounds.width - 2 * pad - sw - 8), gap: 3)
    save.frame = NSRect(x: bounds.width - pad - sw, y: rowY - 1, width: sw, height: round(24 * scale))
    save.autoresizingMask = [.minXMargin]
    content.addSubview(save)
    let status = label(saved ? "Saved in Keychain." : "Not set.", size: 11, alpha: 0.55)
    add(status, height: round(15 * scale))
    return (field, status)
  }

  private func fillModels() {
    let p = ISAAssistantSettings.provider
    let current = ISAAssistantSettings.model(for: p)
    var list = ISAAssistantSettings.cachedModels(for: p)
    if list.isEmpty { list = p.suggestedModels }
    if !list.contains(current) { list.insert(current, at: 0) }
    modelPopup.removeAllItems()
    modelPopup.addItems(withTitles: list)
    modelPopup.selectItem(withTitle: current)
  }

  @objc private func enabledChanged() {
    ISAAssistantSettings.enabled = enabledSwitch.state == .on
    onChange?()
  }

  @objc private func providerChanged() {
    guard let raw = providerPopup.selectedItem?.representedObject as? String, let id = ISAAssistantProviderID(rawValue: raw) else { return }
    ISAAssistantSettings.provider = id
    build()
    onChange?()
  }

  private func save(_ field: NSSecureTextField, _ status: NSTextField, _ account: ISAAssistantKeychain.Account) -> Bool {
    let value = field.stringValue
    guard !value.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
    field.stringValue = ""
    if let error = ISAAssistantKeychain.write(value, for: account) {
      status.stringValue = "Couldn't save: \(error)"
      return false
    }
    status.stringValue = "Saved in Keychain."
    field.placeholderString = "•••••••• saved – paste a new key to replace"
    onChange?()
    return true
  }

  @objc private func saveProviderKey() {
    if save(keyField, keyStatus, ISAAssistantKeychain.account(for: ISAAssistantSettings.provider)) { refreshModels() }
  }
  @objc private func saveTMDBKey() { _ = save(tmdbField, tmdbStatus, .tmdb) }
  @objc private func saveVisionKey() { _ = save(visionField, visionStatus, .vision) }

  @objc private func modelPicked() {
    guard let m = modelPopup.titleOfSelectedItem else { return }
    ISAAssistantSettings.setModel(m, for: ISAAssistantSettings.provider)
    modelStatus.stringValue = "Using \(m)."
    onChange?()
  }

  @objc private func modelTyped() {
    let m = modelField.stringValue.trimmingCharacters(in: .whitespaces)
    guard !m.isEmpty else { return }
    let p = ISAAssistantSettings.provider
    ISAAssistantSettings.setModel(m, for: p)
    modelField.stringValue = ""
    fillModels()
    modelStatus.stringValue = "Using \(m)."
    onChange?()
  }

  @objc func refreshModels() {
    let p = ISAAssistantSettings.provider
    modelStatus.stringValue = "Fetching models…"
    modelTask?.cancel()
    modelTask = Task.detached { [weak self] in
      var message: String
      var list: [String] = []
      if let key = ISAAssistantKeychain.key(ISAAssistantKeychain.account(for: p)) {
        do {
          list = try await p.makeClient().listModels(key: key)
          message = list.isEmpty ? "The provider listed no models." : "\(list.count) models found."
        } catch { message = error.localizedDescription }
      } else {
        message = "Save a key first."
      }
      await MainActor.run {
        guard let self, ISAAssistantSettings.provider == p else { return }
        if !list.isEmpty {
          ISAAssistantSettings.setCachedModels(list, for: p)
          // Keep the chosen model if it is listed, else take the suggested default when listed.
          let current = ISAAssistantSettings.model(for: p)
          if !list.contains(current), list.contains(p.defaultModel) { ISAAssistantSettings.setModel(p.defaultModel, for: p) }
          self.fillModels()
        }
        self.modelStatus.stringValue = message + " Using \(ISAAssistantSettings.model(for: p))."
      }
    }
  }

  /// Test hook: the model status line and the cached list.
  var modelStatusText: String { modelStatus.stringValue }

  override func mouseDown(with event: NSEvent) {}
}
