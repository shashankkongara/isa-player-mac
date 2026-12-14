//
//  ISAAssistantSettingsView.swift
//  ISA Player
//
//  Isa's settings (Beta), drawn in the style of the control bar's panels: on/off, provider, the
//  provider's API key, model, "Speak answers", and two optional keys (TMDB, Google Vision).
//  Keys go straight to the Keychain; nothing else is stored here.
//

import Cocoa

final class ISAAssistantSettingsView: NSView, NSTextFieldDelegate {
  var scale: CGFloat { didSet { build() } }
  var onChange: (() -> Void)?
  private let scroll = NSScrollView()
  private let content = ISAFlippedView()
  private var keyField: ISAKeyField!
  private var tmdbField: ISAKeyField!
  private var visionField: ISAKeyField!
  private var modelButton: ISAMenuButton!
  private var otherField: ISAKeyField?
  private var modelStatus: NSTextField!
  private var showOther = false
  private var modelTask: Task<Void, Never>?
  private var statusText = ""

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

  private var lastWidth: CGFloat = 0
  override func layout() {
    super.layout()
    scroll.frame = bounds
    if abs(bounds.width - lastWidth) > 0.5 { lastWidth = bounds.width; build() }
  }

  func reload() { build() }

  // MARK: Building

  private var y: CGFloat = 0
  private var pad: CGFloat { round(16 * scale) }
  private var inner: CGFloat { max(160, bounds.width - 2 * pad) }

  private func label(_ s: String, size: CGFloat, weight: NSFont.Weight = .regular, alpha: CGFloat = 1) -> NSTextField {
    let l = NSTextField(labelWithString: s)
    l.font = .systemFont(ofSize: round(size * scale), weight: weight)
    l.textColor = NSColor(white: 1, alpha: alpha)
    l.lineBreakMode = .byTruncatingTail
    return l
  }

  private func place(_ v: NSView, height: CGFloat, x: CGFloat? = nil, width: CGFloat? = nil) {
    v.frame = NSRect(x: x ?? pad, y: y, width: width ?? inner, height: height)
    content.addSubview(v)
  }

  private func sectionLabel(_ title: String, tick: Bool = false) {
    let l = label(title.uppercased(), size: 11, weight: .semibold, alpha: 0.5)
    let h = round(16 * scale)
    place(l, height: h, width: inner - round(24 * scale))
    if tick {
      let mark = NSImageView(image: NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: "Saved")?
        .withSymbolConfiguration(.init(pointSize: round(11 * scale), weight: .semibold)) ?? NSImage())
      mark.contentTintColor = NSColor(srgbRed: 0.35, green: 0.85, blue: 0.5, alpha: 1)
      mark.toolTip = "Saved in Keychain"
      let w = ceil(l.intrinsicContentSize.width)
      mark.frame = NSRect(x: pad + w + round(6 * scale), y: y, width: h, height: h)
      content.addSubview(mark)
    }
    y += h + round(7 * scale)
  }

  /// A row with a title on the left and a switch on the right.
  private func switchRow(_ title: String, on: Bool, action: @escaping (Bool) -> Void) {
    let h = round(36 * scale)
    let t = label(title, size: 14)
    let th = ceil(t.intrinsicContentSize.height)
    t.frame = NSRect(x: pad, y: y + (h - th) / 2, width: inner - round(60 * scale), height: th)
    content.addSubview(t)
    let sw = ISAToggle(scale: scale)
    sw.isOn = on
    sw.onChange = action
    let sw_w = round(38 * scale), sw_h = round(22 * scale)
    sw.frame = NSRect(x: pad + inner - sw_w, y: y + (h - sw_h) / 2, width: sw_w, height: sw_h)
    content.addSubview(sw)
    y += h
  }

  private func separator() {
    y += round(8 * scale)
    let line = NSView()
    line.wantsLayer = true
    line.layer?.backgroundColor = NSColor(white: 1, alpha: 0.1).cgColor
    place(line, height: 1)
    y += round(13 * scale)
  }

  private func build() {
    content.subviews.forEach { $0.removeFromSuperview() }
    y = round(6 * scale)
    let p = ISAAssistantSettings.provider
    let fieldH = round(32 * scale)

    switchRow(ISAAssistant.displayName, on: ISAAssistantSettings.enabled) { [weak self] on in
      ISAAssistantSettings.enabled = on
      self?.onChange?()
    }
    separator()

    sectionLabel("Provider")
    let seg = ISASegments(titles: ISAAssistantProviderID.allCases.map { $0.displayName }, scale: scale)
    seg.selected = ISAAssistantProviderID.allCases.firstIndex(of: p) ?? 0
    seg.onChange = { [weak self] i in
      ISAAssistantSettings.provider = ISAAssistantProviderID.allCases[i]
      self?.showOther = false
      self?.statusText = ""
      self?.build()
      self?.onChange?()
    }
    place(seg, height: round(30 * scale))
    y += round(30 * scale) + round(16 * scale)

    let account = ISAAssistantKeychain.account(for: p)
    sectionLabel("\(p.displayName) API key", tick: ISAAssistantKeychain.has(account))
    keyField = ISAKeyField(scale: scale, placeholder: ISAAssistantKeychain.has(account) ? "Paste a new key to replace" : p.keyHint)
    keyField.onSave = { [weak self] value in self?.saveKey(value, account: account, refresh: true) }
    place(keyField, height: fieldH)
    y += fieldH + round(16 * scale)

    sectionLabel("Model")
    modelButton = ISAMenuButton(scale: scale)
    updateModelButton()
    modelButton.onClick = { [weak self] in self?.showModelMenu() }
    place(modelButton, height: fieldH)
    y += fieldH
    if showOther {
      y += round(8 * scale)
      let other = ISAKeyField(scale: scale, placeholder: "Model id, e.g. \(p.defaultModel)", secure: false, button: "Use")
      other.onSave = { [weak self] value in self?.useModel(value) }
      place(other, height: fieldH)
      otherField = other
      y += fieldH
    } else {
      otherField = nil
    }
    modelStatus = label(statusText, size: 11, alpha: 0.55)
    if !statusText.isEmpty {
      y += round(6 * scale)
      place(modelStatus, height: round(15 * scale))
      y += round(15 * scale)
    }
    separator()

    switchRow("Speak answers", on: ISAAssistantSettings.speakAnswers) { on in ISAAssistantSettings.speakAnswers = on }
    separator()

    sectionLabel("TMDB key", tick: ISAAssistantKeychain.has(.tmdb))
    tmdbField = ISAKeyField(scale: scale, placeholder: ISAAssistantKeychain.has(.tmdb) ? "Paste a new key to replace" : "Optional · title, plot and cast")
    tmdbField.onSave = { [weak self] value in self?.saveKey(value, account: .tmdb, refresh: false) }
    tmdbField.toolTip = "This product uses the TMDB API but is not endorsed or certified by TMDB."
    place(tmdbField, height: fieldH)
    y += fieldH + round(16 * scale)

    sectionLabel("Google Vision key", tick: ISAAssistantKeychain.has(.vision))
    visionField = ISAKeyField(scale: scale, placeholder: ISAAssistantKeychain.has(.vision) ? "Paste a new key to replace" : "Optional · image search for “who is this”")
    visionField.onSave = { [weak self] value in self?.saveKey(value, account: .vision, refresh: false) }
    place(visionField, height: fieldH)
    y += fieldH + pad

    content.frame = NSRect(x: 0, y: 0, width: bounds.width, height: max(y, bounds.height))
  }

  // MARK: Keys

  private func saveKey(_ value: String, account: ISAAssistantKeychain.Account, refresh: Bool) {
    let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !v.isEmpty else { return }
    if let error = ISAAssistantKeychain.write(v, for: account) {
      statusText = "Couldn't save the key: \(error)"
    } else {
      statusText = ""
    }
    build()
    onChange?()
    if refresh, statusText.isEmpty { refreshModels() }
  }

  // MARK: Model

  private func updateModelButton() {
    let p = ISAAssistantSettings.provider
    let m = ISAAssistantSettings.model(for: p)
    modelButton.title = ISAAssistantProviderID.prettyModel(m)
    modelButton.hint = ISAAssistantProviderID.hint(for: m)
    modelButton.toolTip = m
  }

  private func showModelMenu() {
    let p = ISAAssistantSettings.provider
    let current = ISAAssistantSettings.model(for: p)
    var list = ISAAssistantSettings.cachedModels(for: p)
    if list.isEmpty { list = p.suggestedModels }
    if !list.contains(current) { list.insert(current, at: 0) }
    let menu = NSMenu()
    menu.appearance = NSAppearance(named: .darkAqua)
    menu.autoenablesItems = false
    let font = NSFont.menuFont(ofSize: round(13 * scale))
    for id in list {
      let item = NSMenuItem(title: id, action: #selector(modelPicked(_:)), keyEquivalent: "")
      item.target = self
      item.representedObject = id
      item.state = id == current ? .on : .off
      let title = NSMutableAttributedString(string: ISAAssistantProviderID.prettyModel(id), attributes: [.font: font])
      if let hint = ISAAssistantProviderID.hint(for: id) {
        title.append(NSAttributedString(string: "   " + hint, attributes: [
          .font: NSFont.menuFont(ofSize: round(11 * scale)), .foregroundColor: NSColor.secondaryLabelColor]))
      }
      item.attributedTitle = title
      item.toolTip = id
      menu.addItem(item)
    }
    menu.addItem(.separator())
    let refresh = NSMenuItem(title: "Refresh list", action: #selector(refreshModels), keyEquivalent: "")
    refresh.target = self
    refresh.isEnabled = ISAAssistantKeychain.has(ISAAssistantKeychain.account(for: p))
    menu.addItem(refresh)
    let other = NSMenuItem(title: "Other…", action: #selector(otherModel), keyEquivalent: "")
    other.target = self
    menu.addItem(other)
    menu.popUp(positioning: nil, at: NSPoint(x: 0, y: modelButton.bounds.height + 4), in: modelButton)
  }

  @objc private func modelPicked(_ sender: NSMenuItem) {
    guard let id = sender.representedObject as? String else { return }
    useModel(id)
  }

  @objc private func otherModel() {
    showOther = true
    build()
    if let otherField { window?.makeFirstResponder(otherField.field) }
  }

  private func useModel(_ id: String) {
    let m = id.trimmingCharacters(in: .whitespaces)
    guard !m.isEmpty else { return }
    ISAAssistantSettings.setModel(m, for: ISAAssistantSettings.provider)
    showOther = false
    statusText = ""
    build()
    onChange?()
  }

  @objc func refreshModels() {
    let p = ISAAssistantSettings.provider
    statusText = "Fetching models…"
    build()
    modelTask?.cancel()
    modelTask = Task.detached { [weak self] in
      var message = ""
      var list: [String] = []
      if let key = ISAAssistantKeychain.key(ISAAssistantKeychain.account(for: p)) {
        do {
          list = try await p.makeClient().listModels(key: key)
          if list.isEmpty { message = "The provider listed no models." }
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
        }
        self.lastRefresh = list.isEmpty ? message : "\(list.count) models found."
        self.statusText = message
        self.build()
      }
    }
  }

  private var lastRefresh = ""
  /// Test hook: the result of the last model refresh and the model in use.
  var modelStatusText: String { lastRefresh + " Using \(ISAAssistantSettings.model(for: ISAAssistantSettings.provider))." }

  override func mouseDown(with event: NSEvent) {}
}

// MARK: - Controls in the panel style

/// A pill switch: accent when on.
final class ISAToggle: NSView {
  var isOn = false { didSet { update(animated: true) } }
  var onChange: ((Bool) -> Void)?
  private let knob = CALayer()
  private let scale: CGFloat

  init(scale: CGFloat) {
    self.scale = scale
    super.init(frame: .zero)
    wantsLayer = true
    knob.backgroundColor = NSColor.white.cgColor
    knob.shadowColor = NSColor.black.cgColor
    knob.shadowOpacity = 0.3
    knob.shadowRadius = 2
    knob.shadowOffset = CGSize(width: 0, height: -1)
    layer?.addSublayer(knob)
    setAccessibilityRole(.checkBox)
  }

  required init?(coder: NSCoder) { fatalError() }

  override func layout() {
    super.layout()
    update(animated: false)
  }

  private func update(animated: Bool) {
    CATransaction.begin()
    CATransaction.setAnimationDuration(animated ? 0.18 : 0)
    layer?.cornerRadius = bounds.height / 2
    layer?.backgroundColor = (isOn ? ISAControlBar.accentHot : NSColor(white: 1, alpha: 0.2)).cgColor
    let inset: CGFloat = 2
    let d = bounds.height - 2 * inset
    knob.cornerRadius = d / 2
    knob.frame = CGRect(x: isOn ? bounds.width - d - inset : inset, y: inset, width: d, height: d)
    CATransaction.commit()
    setAccessibilityValue(isOn)
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) {}
  override func mouseUp(with event: NSEvent) {
    guard bounds.insetBy(dx: -6, dy: -6).contains(convert(event.locationInWindow, from: nil)) else { return }
    isOn.toggle()
    onChange?(isOn)
  }
}

/// Segmented choice: a dark track with the chosen segment lit.
final class ISASegments: NSView {
  var selected = 0 { didSet { update() } }
  var onChange: ((Int) -> Void)?
  private let labels: [NSTextField]
  private let thumb = CALayer()
  private let scale: CGFloat

  init(titles: [String], scale: CGFloat) {
    self.scale = scale
    labels = titles.map { NSTextField(labelWithString: $0) }
    super.init(frame: .zero)
    wantsLayer = true
    layer?.backgroundColor = NSColor(white: 1, alpha: 0.07).cgColor
    layer?.borderWidth = 1
    layer?.borderColor = NSColor(white: 1, alpha: 0.08).cgColor
    thumb.backgroundColor = NSColor(white: 1, alpha: 0.18).cgColor
    layer?.addSublayer(thumb)
    for l in labels { l.alignment = .center; addSubview(l) }
    setAccessibilityRole(.radioGroup)
  }

  required init?(coder: NSCoder) { fatalError() }

  override func layout() {
    super.layout()
    layer?.cornerRadius = round(8 * scale)
    let w = bounds.width / CGFloat(max(1, labels.count))
    for (i, l) in labels.enumerated() {
      let h = ceil(l.intrinsicContentSize.height)
      l.frame = NSRect(x: CGFloat(i) * w, y: (bounds.height - h) / 2, width: w, height: h)
    }
    update()
  }

  private func update() {
    let w = bounds.width / CGFloat(max(1, labels.count))
    CATransaction.begin()
    CATransaction.setAnimationDuration(0.18)
    thumb.frame = CGRect(x: CGFloat(selected) * w + 2, y: 2, width: w - 4, height: bounds.height - 4)
    thumb.cornerRadius = round(6.5 * scale)
    CATransaction.commit()
    for (i, l) in labels.enumerated() {
      l.font = .systemFont(ofSize: round(12.5 * scale), weight: i == selected ? .semibold : .regular)
      l.textColor = NSColor(white: 1, alpha: i == selected ? 1 : 0.6)
    }
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) {}
  override func mouseUp(with event: NSEvent) {
    let p = convert(event.locationInWindow, from: nil)
    guard bounds.contains(p) else { return }
    let i = min(labels.count - 1, max(0, Int(p.x / (bounds.width / CGFloat(max(1, labels.count))))))
    if i != selected { selected = i; onChange?(i) }
  }
}

/// A dark rounded field with a small "Save" pill inside on the right. Return also saves.
final class ISAKeyField: NSView, NSTextFieldDelegate {
  let field: NSTextField
  var onSave: ((String) -> Void)?
  private let button = NSTextField(labelWithString: "")
  private let buttonBack = NSView()
  private let scale: CGFloat

  init(scale: CGFloat, placeholder: String, secure: Bool = true, button title: String = "Save") {
    self.scale = scale
    field = secure ? NSSecureTextField() : NSTextField()
    super.init(frame: .zero)
    wantsLayer = true
    layer?.backgroundColor = NSColor(white: 1, alpha: 0.07).cgColor
    layer?.borderWidth = 1
    layer?.borderColor = NSColor(white: 1, alpha: 0.1).cgColor
    field.isBordered = false
    field.drawsBackground = false
    field.focusRingType = .none
    field.textColor = .white
    field.font = .systemFont(ofSize: round(12.5 * scale))
    field.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
      .font: NSFont.systemFont(ofSize: round(12.5 * scale)), .foregroundColor: NSColor(white: 1, alpha: 0.35)])
    field.cell?.isScrollable = true
    field.cell?.wraps = false
    field.delegate = self
    addSubview(field)
    buttonBack.wantsLayer = true
    buttonBack.layer?.backgroundColor = NSColor(white: 1, alpha: 0.14).cgColor
    addSubview(buttonBack)
    button.stringValue = title
    button.font = .systemFont(ofSize: round(11.5 * scale), weight: .semibold)
    button.textColor = .white
    button.alignment = .center
    addSubview(button)
  }

  required init?(coder: NSCoder) { fatalError() }

  override func layout() {
    super.layout()
    layer?.cornerRadius = round(8 * scale)
    let bw = ceil(button.intrinsicContentSize.width) + round(20 * scale)
    let bh = bounds.height - round(8 * scale)
    buttonBack.frame = NSRect(x: bounds.width - bw - round(4 * scale), y: (bounds.height - bh) / 2, width: bw, height: bh)
    buttonBack.layer?.cornerRadius = round(6 * scale)
    let th = ceil(button.intrinsicContentSize.height)
    button.frame = NSRect(x: buttonBack.frame.minX, y: (bounds.height - th) / 2, width: bw, height: th)
    let fh = ceil(field.intrinsicContentSize.height)
    field.frame = NSRect(x: round(10 * scale), y: (bounds.height - fh) / 2, width: buttonBack.frame.minX - round(16 * scale), height: fh)
  }

  private func save() {
    let v = field.stringValue
    guard !v.trimmingCharacters(in: .whitespaces).isEmpty else { return }
    field.stringValue = ""
    onSave?(v)
  }

  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    if selector == #selector(insertNewline(_:)) { save(); return true }
    return false
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) {
    if buttonBack.frame.contains(convert(event.locationInWindow, from: nil)) {
      buttonBack.layer?.backgroundColor = NSColor(white: 1, alpha: 0.28).cgColor
    } else {
      window?.makeFirstResponder(field)
    }
  }
  override func mouseUp(with event: NSEvent) {
    buttonBack.layer?.backgroundColor = NSColor(white: 1, alpha: 0.14).cgColor
    if buttonBack.frame.contains(convert(event.locationInWindow, from: nil)) { save() }
  }
}

/// A dark row that shows a choice and opens a menu: "Gemini 3.8 Flash  fast   ⌃⌄".
final class ISAMenuButton: NSView {
  var title = "" { didSet { update() } }
  var hint: String? { didSet { update() } }
  var onClick: (() -> Void)?
  private let label = NSTextField(labelWithString: "")
  private let hintLabel = NSTextField(labelWithString: "")
  private let chevron = NSImageView()
  private let scale: CGFloat
  private var hovering = false { didSet { update() } }

  init(scale: CGFloat) {
    self.scale = scale
    super.init(frame: .zero)
    wantsLayer = true
    layer?.borderWidth = 1
    layer?.borderColor = NSColor(white: 1, alpha: 0.1).cgColor
    for v in [label, hintLabel, chevron] as [NSView] { addSubview(v) }
    chevron.image = NSImage(systemSymbolName: "chevron.up.chevron.down", accessibilityDescription: nil)?
      .withSymbolConfiguration(.init(pointSize: round(10 * scale), weight: .semibold))
    chevron.contentTintColor = NSColor(white: 1, alpha: 0.55)
    setAccessibilityRole(.popUpButton)
    update()
  }

  required init?(coder: NSCoder) { fatalError() }

  private func update() {
    label.stringValue = title
    label.font = .systemFont(ofSize: round(13 * scale), weight: .medium)
    label.textColor = .white
    hintLabel.stringValue = hint ?? ""
    hintLabel.font = .systemFont(ofSize: round(10.5 * scale), weight: .medium)
    hintLabel.textColor = NSColor(white: 1, alpha: 0.45)
    layer?.backgroundColor = NSColor(white: 1, alpha: hovering ? 0.11 : 0.07).cgColor
    setAccessibilityValue(title)
    needsLayout = true
  }

  override func layout() {
    super.layout()
    layer?.cornerRadius = round(8 * scale)
    let lh = ceil(label.intrinsicContentSize.height)
    let lw = min(ceil(label.intrinsicContentSize.width) + 2, bounds.width * 0.7)
    label.frame = NSRect(x: round(10 * scale), y: (bounds.height - lh) / 2, width: lw, height: lh)
    let hh = ceil(hintLabel.intrinsicContentSize.height)
    hintLabel.frame = NSRect(x: label.frame.maxX + round(8 * scale), y: (bounds.height - hh) / 2,
                             width: ceil(hintLabel.intrinsicContentSize.width) + 2, height: hh)
    let c = chevron.intrinsicContentSize
    chevron.frame = NSRect(x: bounds.width - c.width - round(10 * scale), y: (bounds.height - c.height) / 2, width: c.width, height: c.height)
  }

  override func updateTrackingAreas() {
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
  }
  override func mouseEntered(with event: NSEvent) { hovering = true }
  override func mouseExited(with event: NSEvent) { hovering = false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) { onClick?() }
}
