//
//  ISASubtitleStyle.swift
//  ISA Player
//
//  "Subtitle Style…": a small floating panel to change how subtitles look while the video plays –
//  streaming-app presets, font (popular ones first, each shown in its own face), size, colour,
//  bold, outline, shadow, background box + opacity, position. Every change is written to the
//  app's settings at once (IINA turns those settings into mpv options live), so it is saved and
//  used for every video opened afterwards.
//

import Cocoa

extension Preference.Key {
  static let isaSubBackground = Preference.Key("isaSubBackground")              // Bool: box behind text
  static let isaSubBackgroundColor = Preference.Key("isaSubBackgroundColor")    // mpv colour, opaque
  static let isaSubBackgroundOpacity = Preference.Key("isaSubBackgroundOpacity") // 0...1
  static let isaSubPreset = Preference.Key("isaSubPreset")                      // last chosen preset name
}

/// Everything the panel controls. Stored in IINA's own subtitle settings plus the isaSub* keys.
struct ISASubtitleStyle: Equatable {
  var font = "Helvetica Neue"
  var size: Double = 36
  var color = NSColor.white
  var bold = false
  var outline: Double = 1.6
  var shadow: Double = 0.6
  var background = false
  var backgroundColor = NSColor.black
  var backgroundOpacity: Double = 0.6
  var position: Double = 100           // 100 = bottom edge, lower = higher on screen
  var restyleASS = false               // also restyle subtitles that bring their own styles (ASS)

  /// Compared at the precision the panel shows (settings are stored as Float: 1.6 → 1.60000002).
  static func == (a: Self, b: Self) -> Bool {
    func r(_ x: Double) -> Int { Int((x * 100).rounded()) }
    func c(_ x: NSColor) -> [Int] {
      let s = x.usingColorSpace(.sRGB) ?? x
      return [s.redComponent, s.greenComponent, s.blueComponent, s.alphaComponent].map { Int(($0 * 255).rounded()) }
    }
    return a.font == b.font && r(a.size) == r(b.size) && c(a.color) == c(b.color) && a.bold == b.bold
      && r(a.outline) == r(b.outline) && r(a.shadow) == r(b.shadow) && a.background == b.background
      && c(a.backgroundColor) == c(b.backgroundColor)
      && r(a.backgroundOpacity) == r(b.backgroundOpacity) && r(a.position) == r(b.position)
  }

  // MARK: Presets – looks modelled on the big streaming apps, using fonts every Mac has.

  static let isaDefault = ISASubtitleStyle()

  static let presets: [(name: String, style: ISASubtitleStyle)] = [
    ("ISA Default", isaDefault),
    ("Netflix style", ISASubtitleStyle(font: "Helvetica Neue", size: 40, bold: false, outline: 1.2, shadow: 1.2)),
    ("Prime Video style", ISASubtitleStyle(font: "Arial", size: 40, outline: 0, shadow: 0,
                                           background: true, backgroundOpacity: 0.55)),
    ("Apple TV+ style", ISASubtitleStyle(font: "Helvetica", size: 40, bold: true, outline: 0.8, shadow: 1.5)),
    ("YouTube style", ISASubtitleStyle(font: "Arial", size: 36, outline: 0, shadow: 0,
                                       background: true, backgroundOpacity: 0.75)),
    ("Disney+ style", ISASubtitleStyle(font: "Avenir Next", size: 40, bold: true, outline: 1.6, shadow: 0.9)),
    ("Classic yellow (DVD)", ISASubtitleStyle(font: "Arial", size: 40, color: NSColor(srgbRed: 1, green: 0.9, blue: 0.2, alpha: 1),
                                              bold: true, outline: 2.4, shadow: 0.9)),
    ("Large & easy to read", ISASubtitleStyle(font: "Verdana", size: 52, bold: true, outline: 2.4, shadow: 0.9)),
  ]

  /// Popular subtitle fonts first (only those installed), with the service they resemble.
  static let popularFonts: [(family: String, note: String)] = [
    ("Helvetica Neue", "Netflix-like"),
    ("Arial", "Prime Video / YouTube-like"),
    ("SF Pro", "Apple TV+"),
    ("Helvetica", "Apple TV+-like"),
    ("Avenir Next", "Disney+-like"),
    ("Roboto", "YouTube / Android"),
    ("Inter", "modern apps"),
    ("Verdana", "BBC-like, very readable"),
    ("Tahoma", "Windows players"),
    ("Trebuchet MS", ""),
    ("Gill Sans", ""),
    ("Futura", ""),
    ("Lucida Grande", ""),
    ("Georgia", "serif"),
  ]

  // MARK: Settings

  static func load() -> ISASubtitleStyle {
    var s = ISASubtitleStyle()
    s.font = Preference.string(for: .subTextFont) ?? s.font
    s.size = Double(Preference.float(for: .subTextSize))
    s.color = color(Preference.string(for: .subTextColorString)) ?? .white
    s.bold = Preference.bool(for: .subBold)
    s.background = Preference.bool(for: .isaSubBackground)
    s.backgroundColor = color(Preference.string(for: .isaSubBackgroundColor)) ?? .black
    s.backgroundOpacity = Preference.object(for: .isaSubBackgroundOpacity) == nil ? 0.6 : Double(Preference.float(for: .isaSubBackgroundOpacity))
    if !s.background {
      s.outline = Double(Preference.float(for: .subBorderSize))
      s.shadow = Double(Preference.float(for: .subShadowSize))
    } else {
      s.outline = Preference.object(for: Key.outlineMemo) == nil ? 0 : Double(Preference.float(for: Key.outlineMemo))
      s.shadow = Preference.object(for: Key.shadowMemo) == nil ? 0 : Double(Preference.float(for: Key.shadowMemo))
    }
    s.position = Double(Preference.float(for: .subPos))
    s.restyleASS = Preference.integer(for: .subOverrideLevel) == Preference.SubOverrideLevel.force.rawValue
    return s
  }

  private enum Key {
    static let outlineMemo = Preference.Key("isaSubOutlineMemo")   // outline/shadow kept while the box is on
    static let shadowMemo = Preference.Key("isaSubShadowMemo")
  }

  /// Writes the style to settings; IINA applies each one to mpv immediately.
  func save() {
    // Only write settings that really change: each write makes mpv re-render the subtitle, and a
    // burst of a dozen writes per slider step showed half-updated subtitles in recordings.
    func setIfChanged(_ value: Any, _ key: Preference.Key) {
      let old = Preference.object(for: key)
      switch value {
      case let v as Float:
        if let o = old as? NSNumber, abs(o.floatValue - v) < 0.0001 { return }
      case let v as Bool:
        if let o = old as? NSNumber, o.boolValue == v { return }
      case let v as Int:
        if let o = old as? NSNumber, o.intValue == v { return }
      case let v as String:
        if let o = old as? String, o == v { return }
      default: break
      }
      Preference.set(value, for: key)
    }
    setIfChanged(font, .subTextFont)
    setIfChanged(Float(size), .subTextSize)
    setIfChanged(color.mpvColorString, .subTextColorString)
    setIfChanged(bold, .subBold)
    setIfChanged(Float(position), .subPos)
    setIfChanged(background, .isaSubBackground)
    setIfChanged(backgroundColor.mpvColorString, .isaSubBackgroundColor)
    setIfChanged(Float(backgroundOpacity), .isaSubBackgroundOpacity)
    setIfChanged(Float(outline), Key.outlineMemo)
    setIfChanged(Float(shadow), Key.shadowMemo)
    setIfChanged((restyleASS ? Preference.SubOverrideLevel.force : .scale).rawValue, .subOverrideLevel)
    setIfChanged(NSColor.black.mpvColorString, .subBorderColorString)
    if background {
      // Box behind the whole text block, in the background colour; the outline size is its padding.
      setIfChanged(Preference.SubBorderStyle.backgroundBox.rawValue, .subBorderStyle)
      setIfChanged(backgroundColor.withAlphaComponent(backgroundOpacity).mpvColorString, .subShadowColorString)
      setIfChanged(Float(max(outline, 0)), .subBorderSize)
      setIfChanged(Float(0), .subShadowSize)
    } else {
      setIfChanged(Preference.SubBorderStyle.outlineAndShadow.rawValue, .subBorderStyle)
      setIfChanged(NSColor.black.withAlphaComponent(0.75).mpvColorString, .subShadowColorString)
      setIfChanged(Float(outline), .subBorderSize)
      setIfChanged(Float(shadow), .subShadowSize)
    }
  }

  static func color(_ mpv: String?) -> NSColor? {
    guard let parts = mpv?.split(separator: "/").compactMap({ Double($0) }), parts.count >= 3 else { return nil }
    return NSColor(srgbRed: parts[0], green: parts[1], blue: parts[2], alpha: parts.count > 3 ? parts[3] : 1)
  }
}

// MARK: - Panel

final class ISASubtitleStylePanel: NSObject, NSWindowDelegate {
  static let shared = ISASubtitleStylePanel()

  private var panel: NSPanel?
  private var style = ISASubtitleStyle.load()
  private var updating = false



  private let presetPopup = NSPopUpButton()
  private let fontPopup = NSPopUpButton()
  private let sizeSlider = NSSlider(value: 36, minValue: 20, maxValue: 80, target: nil, action: nil)
  private let sizeLabel = NSTextField(labelWithString: "")
  private let colorWell = NSColorWell()
  private let boldBox = NSButton(checkboxWithTitle: "Bold", target: nil, action: nil)
  private let outlineSlider = NSSlider(value: 1.6, minValue: 0, maxValue: 6, target: nil, action: nil)
  private let outlineLabel = NSTextField(labelWithString: "")
  private let shadowSlider = NSSlider(value: 0.6, minValue: 0, maxValue: 4.8, target: nil, action: nil)
  private let shadowLabel = NSTextField(labelWithString: "")
  private let backgroundBox = NSButton(checkboxWithTitle: "Box behind text", target: nil, action: nil)
  private let backgroundWell = NSColorWell()
  private let opacitySlider = NSSlider(value: 0.6, minValue: 0, maxValue: 1, target: nil, action: nil)
  private let opacityLabel = NSTextField(labelWithString: "")
  private let positionSlider = NSSlider(value: 100, minValue: 60, maxValue: 100, target: nil, action: nil)
  private let positionLabel = NSTextField(labelWithString: "")
  private let assBox = NSButton(checkboxWithTitle: "Restyle ASS subtitles too", target: nil, action: nil)
  private let preview = ISASubtitlePreview()
  private var outlineTitle: NSTextField!

  func show() {
    if panel == nil { build() }
    style = ISASubtitleStyle.load()
    refreshControls()
    panel?.makeKeyAndOrderFront(nil)
  }

  private func build() {
    let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 520, height: 560),
                    styleMask: [.titled, .closable, .utilityWindow, .hudWindow, .nonactivatingPanel],
                    backing: .buffered, defer: false)
    p.title = "Subtitle Style"
    p.isFloatingPanel = true
    p.hidesOnDeactivate = false
    p.becomesKeyOnlyIfNeeded = true
    p.isReleasedWhenClosed = false
    p.delegate = self

    // Presets
    presetPopup.addItem(withTitle: "Custom")
    ISASubtitleStyle.presets.forEach { presetPopup.addItem(withTitle: $0.name) }
    presetPopup.target = self; presetPopup.action = #selector(presetChosen(_:))

    // Fonts: popular ones (installed) first, then every font family.
    let installed = Set(NSFontManager.shared.availableFontFamilies)
    let menu = NSMenu()
    menu.addItem(Self.header("Popular for subtitles"))
    for f in ISASubtitleStyle.popularFonts where installed.contains(f.family) {
      menu.addItem(fontItem(f.family, note: f.note))
    }
    menu.addItem(.separator())
    menu.addItem(Self.header("All fonts"))
    for family in NSFontManager.shared.availableFontFamilies.sorted() where !family.hasPrefix(".") {
      menu.addItem(fontItem(family, note: ""))
    }
    fontPopup.menu = menu
    fontPopup.target = self; fontPopup.action = #selector(changed(_:))

    // Snap points: a drag changes the subtitle only when it reaches the next point, so the paused
    // video redraws a handful of times instead of on every pixel of movement (each redraw can
    // flicker, see apply()). Size every 4, outline 0.4, shadow 0.3, opacity 5%, position 5%.
    for (slider, ticks) in [(sizeSlider, 16), (outlineSlider, 16), (shadowSlider, 17),
                            (opacitySlider, 21), (positionSlider, 9)] {
      slider.numberOfTickMarks = ticks
      slider.allowsTickMarkValuesOnly = true
      slider.tickMarkPosition = .below
    }
    for c in [sizeSlider, outlineSlider, shadowSlider, opacitySlider, positionSlider] {
      c.target = self; c.action = #selector(changed(_:)); c.isContinuous = true
    }
    for c in [boldBox, backgroundBox, assBox] { c.target = self; c.action = #selector(changed(_:)) }
    for w in [colorWell, backgroundWell] { w.target = self; w.action = #selector(changed(_:)) }
    for l in [sizeLabel, outlineLabel, shadowLabel, opacityLabel, positionLabel] {
      l.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
      l.textColor = .secondaryLabelColor
      l.widthAnchor.constraint(equalToConstant: 64).isActive = true
    }
    let textColors = NSStackView(views: [colorWell, swatch(.white), swatch(NSColor(srgbRed: 1, green: 0.9, blue: 0.2, alpha: 1)), boldBox])
    textColors.spacing = 8
    let bgRow = NSStackView(views: [backgroundBox, backgroundWell])
    bgRow.spacing = 8
    for w in [colorWell, backgroundWell] {
      w.widthAnchor.constraint(equalToConstant: 44).isActive = true
      w.heightAnchor.constraint(equalToConstant: 22).isActive = true
    }
    outlineTitle = Self.label("Outline")

    let grid = NSGridView(views: [
      [Self.label("Preset"), presetPopup, NSGridCell.emptyContentView],
      [Self.label("Font"), fontPopup, NSGridCell.emptyContentView],
      [Self.label("Size"), sizeSlider, sizeLabel],
      [Self.label("Text"), textColors, NSGridCell.emptyContentView],
      [outlineTitle, outlineSlider, outlineLabel],
      [Self.label("Shadow"), shadowSlider, shadowLabel],
      [Self.label("Background"), bgRow, NSGridCell.emptyContentView],
      [Self.label("Opacity"), opacitySlider, opacityLabel],
      [Self.label("Position"), positionSlider, positionLabel],
      [NSGridCell.emptyContentView, assBox, NSGridCell.emptyContentView],
    ])
    grid.rowSpacing = 10
    grid.columnSpacing = 10
    grid.column(at: 0).xPlacement = .trailing
    grid.column(at: 1).width = 300
    grid.rowAlignment = .firstBaseline
    for i in 0..<grid.numberOfRows { grid.row(at: i).yPlacement = .center }

    let reset = NSButton(title: "Reset to ISA Default", target: self, action: #selector(resetDefault(_:)))
    reset.bezelStyle = .rounded
    let hint = NSTextField(wrappingLabelWithString: "Changes show on the video straight away and are saved for every video.")
    hint.font = .systemFont(ofSize: 11)
    hint.textColor = .secondaryLabelColor
    let bottom = NSStackView(views: [hint, reset])
    bottom.distribution = .fill

    preview.heightAnchor.constraint(equalToConstant: 110).isActive = true
    let stack = NSStackView(views: [preview, grid, bottom])
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 14
    stack.edgeInsets = NSEdgeInsets(top: 14, left: 16, bottom: 16, right: 16)
    stack.translatesAutoresizingMaskIntoConstraints = false
    let content = NSView()
    content.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
      stack.topAnchor.constraint(equalTo: content.topAnchor),
      stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
      preview.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32),
      bottom.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32),
    ])
    p.contentView = content
    p.setContentSize(content.fittingSize)
    // Top right of the player window, else the screen.
    if let w = PlayerCore.active.mainWindow.window, w.isVisible {
      p.setFrameTopLeftPoint(NSPoint(x: w.frame.maxX - p.frame.width - 20, y: w.frame.maxY - 40))
    } else {
      p.center()
    }
    panel = p
  }

  private func fontItem(_ family: String, note: String) -> NSMenuItem {
    let item = NSMenuItem(title: family, action: nil, keyEquivalent: "")
    item.representedObject = family
    let title = NSMutableAttributedString(string: family, attributes: [
      .font: NSFont(name: family, size: 14) ?? NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: 14) ?? .systemFont(ofSize: 14),
    ])
    if !note.isEmpty {
      title.append(NSAttributedString(string: "   \(note)", attributes: [
        .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor,
      ]))
    }
    item.attributedTitle = title
    return item
  }

  private static func header(_ text: String) -> NSMenuItem {
    let item = NSMenuItem(title: text, action: nil, keyEquivalent: "")
    item.isEnabled = false
    return item
  }

  private static func label(_ text: String) -> NSTextField {
    let l = NSTextField(labelWithString: text)
    l.font = .systemFont(ofSize: 12, weight: .medium)
    return l
  }

  private func swatch(_ color: NSColor) -> NSButton {
    let b = NSButton(title: "", target: self, action: #selector(swatchClicked(_:)))
    b.isBordered = false
    b.wantsLayer = true
    b.layer?.backgroundColor = color.cgColor
    b.layer?.cornerRadius = 9
    b.layer?.borderWidth = 1
    b.layer?.borderColor = NSColor.gray.cgColor
    b.widthAnchor.constraint(equalToConstant: 18).isActive = true
    b.heightAnchor.constraint(equalToConstant: 18).isActive = true
    b.toolTip = color == .white ? "White" : "Yellow"
    b.identifier = NSUserInterfaceItemIdentifier(color.mpvColorString)
    return b
  }

  // MARK: Controls ↔ style

  private func refreshControls() {
    updating = true
    defer { updating = false }
    if let item = fontPopup.menu?.items.first(where: { $0.representedObject as? String == style.font }) {
      fontPopup.select(item)
    } else {
      fontPopup.menu?.insertItem(fontItem(style.font, note: ""), at: 1)
      fontPopup.selectItem(at: 1)
    }
    sizeSlider.doubleValue = style.size
    colorWell.color = style.color
    boldBox.state = style.bold ? .on : .off
    outlineSlider.doubleValue = style.outline
    shadowSlider.doubleValue = style.shadow
    backgroundBox.state = style.background ? .on : .off
    backgroundWell.color = style.backgroundColor
    opacitySlider.doubleValue = style.backgroundOpacity
    positionSlider.doubleValue = style.position
    assBox.state = style.restyleASS ? .on : .off
    let preset = ISASubtitleStyle.presets.first { $0.style == style }?.name
    presetPopup.selectItem(withTitle: preset ?? "Custom")
    updateLabels()
  }

  private func updateLabels() {
    sizeLabel.stringValue = String(format: "%.0f", style.size)
    outlineLabel.stringValue = style.outline == 0 ? "off" : String(format: "%.1f", style.outline)
    shadowLabel.stringValue = style.shadow == 0 ? "off" : String(format: "%.1f", style.shadow)
    opacityLabel.stringValue = String(format: "%.0f%%", style.backgroundOpacity * 100)
    positionLabel.stringValue = style.position >= 99.5 ? "bottom" : String(format: "%.0f%%", style.position)
    outlineTitle.stringValue = style.background ? "Box padding" : "Outline"
    shadowSlider.isEnabled = !style.background
    opacitySlider.isEnabled = style.background
    backgroundWell.isEnabled = style.background
    preview.style = style
  }

  @objc private func changed(_ sender: Any?) {
    guard !updating else { return }
    let before = style
    if let family = fontPopup.selectedItem?.representedObject as? String { style.font = family }
    style.size = sizeSlider.doubleValue.rounded()
    style.color = colorWell.color
    style.bold = boldBox.state == .on
    style.outline = (outlineSlider.doubleValue * 10).rounded() / 10
    style.shadow = (shadowSlider.doubleValue * 10).rounded() / 10
    style.background = backgroundBox.state == .on
    style.backgroundColor = backgroundWell.color
    style.backgroundOpacity = (opacitySlider.doubleValue * 100).rounded() / 100
    style.position = positionSlider.doubleValue.rounded()
    style.restyleASS = assBox.state == .on
    guard style != before || style.restyleASS != before.restyleASS else { return }
    presetPopup.selectItem(withTitle: ISASubtitleStyle.presets.first { $0.style == style }?.name ?? "Custom")
    apply()
  }

  @objc private func swatchClicked(_ sender: NSButton) {
    guard let c = ISASubtitleStyle.color(sender.identifier?.rawValue) else { return }
    colorWell.color = c
    changed(nil)
  }

  @objc private func presetChosen(_ sender: NSPopUpButton) {
    guard let preset = ISASubtitleStyle.presets.first(where: { $0.name == sender.titleOfSelectedItem }) else { return }
    let restyle = style.restyleASS
    style = preset.style
    style.restyleASS = restyle
    refreshControls()
    apply()
  }

  @objc private func resetDefault(_ sender: Any?) {
    style = .isaDefault
    refreshControls()
    apply()
  }

  /// Save (→ mpv, live) and redraw paused frames so the change is visible at once.
  /// mpv's own redraw of a blended subtitle on a paused frame is unreliable in this engine
  /// (recordings: blank frames, mixed-up letters), so a paused frame is redrawn with "seek 0"
  /// (clean, but at most ~7 times a second). See the skill's Subtitle Style notes.
  private func apply() {
    updateLabels()
    style.save()
    Preference.set(presetPopup.titleOfSelectedItem ?? "Custom", for: .isaSubPreset)
    scheduleRedraw()
  }

  private var redrawPending = false
  private func scheduleRedraw() {
    guard !redrawPending else { return }
    redrawPending = true
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
      self?.redrawPending = false
      PlayerCore.playerCores.filter { $0.info.state.active }.forEach { $0.isaRedrawSubtitlesIfPaused() }
    }
  }

  /// Testing over IPC: "script-message isa-substyle preset <name>" / "show"
  func handleMessage(_ args: [String]) {
    switch args.first {
    case "show": show()
    case "set":
      // "set size 48" / "set outline 2.5" – same path as dragging the slider (for recording tests)
      guard args.count >= 3, let v = Double(args[2]) else { return }
      if panel == nil { show() }
      // Snapped like the sliders (size every 4, outline every 0.4); same value → nothing happens.
      let before = style
      if args[1] == "size" { style.size = (v / 4).rounded() * 4 }
      else if args[1] == "outline" { style.outline = ((v / 0.4).rounded() * 0.4 * 10).rounded() / 10 }
      else { return }
      guard style != before else { return }
      if panel != nil { refreshControls() }
      apply()
    case "preset":
      let name = args.dropFirst().joined(separator: " ")
      if let p = ISASubtitleStyle.presets.first(where: { $0.name.lowercased().hasPrefix(name.lowercased()) }) {
        style = p.style
        if panel != nil { refreshControls() }
        style.save()
        scheduleRedraw()
      }
    default: break
    }
  }
}

// MARK: - Preview

/// Sample line over a dark picture, drawn with the current style (an approximation of libass).
final class ISASubtitlePreview: NSView {
  var style = ISASubtitleStyle() { didSet { needsDisplay = true } }

  override func draw(_ dirtyRect: NSRect) {
    let path = NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8)
    path.addClip()
    NSGradient(colors: [NSColor(srgbRed: 0.18, green: 0.32, blue: 0.45, alpha: 1),
                        NSColor(srgbRed: 0.55, green: 0.42, blue: 0.30, alpha: 1)])?.draw(in: bounds, angle: -20)

    // mpv sizes are relative to a 720-line screen; scale to this box's height.
    let scale = bounds.height / 260
    let size = max(8, style.size * scale * 1.0)
    let base = NSFontManager.shared.font(withFamily: style.font, traits: style.bold ? .boldFontMask : [], weight: style.bold ? 9 : 5, size: size)
      ?? NSFont.systemFont(ofSize: size, weight: style.bold ? .bold : .regular)
    let shadow = NSShadow()
    if !style.background && style.shadow > 0 {
      shadow.shadowOffset = NSSize(width: style.shadow * scale * 1.5, height: -style.shadow * scale * 1.5)
      shadow.shadowColor = NSColor.black.withAlphaComponent(0.75)
    }
    var attrs: [NSAttributedString.Key: Any] = [.font: base, .foregroundColor: style.color, .shadow: shadow]
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    attrs[.paragraphStyle] = paragraph
    let text = "This is how your subtitles will look."
    let size2 = (text as NSString).size(withAttributes: attrs)
    let bottom = bounds.minY + 10 + (100 - style.position) / 40 * (bounds.height - 30)
    let rect = NSRect(x: bounds.midX - size2.width / 2, y: bottom, width: size2.width, height: size2.height)
    if style.background {
      let pad = max(2, style.outline * scale * 3)
      style.backgroundColor.withAlphaComponent(style.backgroundOpacity).setFill()
      NSBezierPath(roundedRect: rect.insetBy(dx: -pad - 4, dy: -pad), xRadius: 2, yRadius: 2).fill()
    } else if style.outline > 0 {
      // Outline behind the letters (stroke first, then the fill on top), like libass.
      var outline = attrs
      outline[.strokeColor] = NSColor.black
      outline[.strokeWidth] = style.outline / 36 * 100 * 0.12 * 2   // % of font size, both sides
      (text as NSString).draw(in: rect, withAttributes: outline)
      attrs[.shadow] = nil
    }
    (text as NSString).draw(in: rect, withAttributes: attrs)
  }
}
