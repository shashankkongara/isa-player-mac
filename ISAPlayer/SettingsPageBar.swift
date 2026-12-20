//
//  SettingsPageBar.swift
//  ISA Player
//
//  Settings > Playback Bar: choose one of the four layouts and change its colour, theme, sizes, glow,
//  buttons and what it shows. Every change is on the player's bar (and in the pictures here) at once.
//  Each layout keeps its own settings.
//

import Cocoa

final class SettingsPageBar: SettingsPage {
  override var identifier: String { "bar" }
  override var title: String { "Playback Bar" }
  override var image: NSImage { .sf("play.rectangle", withConfiguration: symbolConfiguration)! }
  override var localizationTable: String { "SettingsUILocalizable" }

  override func content() -> [SettingsSection] { sections { section { ISABarEditorContainer() } } }

  override var showSubSections: Bool { false }

  /// `test`: size of the window and scroll position, without bringing the app to the front.
  static func open(test: (size: NSSize, scroll: CGFloat)? = nil) {
    let w = SettingsWindow.default
    w.show()
    if let i = w.pages.firstIndex(where: { $0 is SettingsPageBar }) {
      w.navigateTo(page: w.pages[i].identifier)
    }
    if let test {
      w.setContentSize(test.size)
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
        guard let scroll = w.isaContentScroll, let doc = scroll.documentView else { return }
        doc.scroll(NSPoint(x: 0, y: test.scroll - scroll.contentInsets.top))
      }
    } else {
      NSApp.activate(ignoringOtherApps: true)
    }
  }
}

private final class ISABarEditorContainer: SettingsContainer {
  lazy var itemID = SettingsContainerUUID.next()
  func makeView() -> NSView { ISABarEditor(tag: itemID) }
  func registerSearchEntry(context: SettingsSearch.Context) {
    for name in ["Playback bar layout", "Playback bar colour", "Playback bar theme", "Playback bar size", "Playback bar buttons",
                 "Playback bar glow", "Centre buttons"] { context.add(itemID, name, isMain: true) }
  }
}

// MARK: - A picture of the bar over a drawn film scene

/// The real bar view with sample values, over a simple evening landscape.
private final class ISABarPicture: NSView {
  private let sky = CAGradientLayer()
  private let hills = CAShapeLayer()
  private let front = CAShapeLayer()
  let face: ISABarFace
  /// Width of the window the picture stands for.
  var windowWidth: CGFloat = 1440 { didSet { needsLayout = true } }
  var usesMouse = false

  static func sample(_ layout: ISABarLayout) -> ISABarFace.State {
    var s = ISABarFace.State()
    s.paused = false
    s.position = 0.38
    s.buffered = 0.5
    s.chapters = [0, 0.16, 0.33, 0.56, 0.78]
    s.elapsed = "42:10"
    s.remaining = "-1:08:35"
    s.audioName = "English"
    s.subtitlesOn = false
    s.title = "The Long Way Home"
    s.subtitle = "Harbour Lights · Season 1 · Episode 8"
    s.badges = ["4K", "DOLBY VISION", "5.1"]
    s.endsAt = "Ends at 9:42 PM"
    return s
  }

  init(layout: ISABarLayout, moving: Bool) {
    face = ISABarFace(design: layout, style: ISABarDesign.style(layout))
    face.allowsMotion = moving
    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = true
    layer?.cornerRadius = 8
    sky.colors = [0x1C2B4A, 0x50567E, 0xC98A6B].map { ISABarPalette.hex($0).cgColor }
    sky.locations = [0, 0.5, 1]
    sky.startPoint = CGPoint(x: 0.5, y: 1)
    sky.endPoint = CGPoint(x: 0.5, y: 0)
    hills.fillColor = ISABarPalette.hex(0x34405C).cgColor
    front.fillColor = ISABarPalette.hex(0x1A2233).cgColor
    for l in [sky, hills, front] { layer?.addSublayer(l) }
    addSubview(face)
    face.show(Self.sample(layout))
  }

  required init?(coder: NSCoder) { fatalError() }

  func refresh() {
    face.set(design: face.design, style: ISABarDesign.style(face.design))
    needsLayout = true
  }

  func set(_ layout: ISABarLayout) {
    face.set(design: layout, style: ISABarDesign.style(layout))
    face.show(Self.sample(layout))
    needsLayout = true
  }

  override func layout() {
    super.layout()
    let k = bounds.width / windowWidth
    guard k > 0 else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    sky.frame = bounds
    let w = bounds.width, h = bounds.height
    func land(_ base: CGFloat, _ height: CGFloat, _ peaks: [(CGFloat, CGFloat)]) -> CGPath {
      let p = CGMutablePath()
      p.move(to: CGPoint(x: 0, y: 0))
      p.addLine(to: CGPoint(x: 0, y: h * base))
      var last: CGFloat = 0
      for (x, y) in peaks {
        let mid = (last + x) / 2 * w
        p.addCurve(to: CGPoint(x: x * w, y: h * (base + height * y)), control1: CGPoint(x: mid, y: p.currentPoint.y), control2: CGPoint(x: mid, y: h * (base + height * y)))
        last = x
      }
      p.addLine(to: CGPoint(x: w, y: 0))
      p.closeSubpath()
      return p
    }
    hills.path = land(0.48, 0.25, [(0.22, 0.9), (0.42, 0.2), (0.68, 1), (0.86, 0.35), (1, 0.6)])
    front.path = land(0.34, 0.2, [(0.15, 0.1), (0.38, 0.8), (0.62, 0.15), (0.85, 0.7), (1, 0.4)])
    CATransaction.commit()
    // Like a window `windowWidth` points wide, made smaller as a whole.
    let scale = k * min(2.2, max(0.62, windowWidth / 1440))
    face.fixedScale = scale
    face.frame = NSRect(x: 0, y: 0, width: bounds.width, height: ISABarFace.height(scale: scale, design: face.design, style: face.style))
    face.needsLayout = true
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

// MARK: - Layout card

private final class ISABarCard: NSControl {
  let design: ISABarLayout
  private let picture: ISABarPicture
  private let name = NSTextField(labelWithString: "")
  private let check = NSImageView()
  private let frameLayer = CALayer()
  var isChosen = false { didSet { restyle() } }

  init(_ design: ISABarLayout) {
    self.design = design
    picture = ISABarPicture(layout: design, moving: false)
    super.init(frame: .zero)
    wantsLayer = true
    translatesAutoresizingMaskIntoConstraints = false
    name.stringValue = design.name
    name.font = .systemFont(ofSize: 12, weight: .medium)
    toolTip = design.summary
    check.image = .sf("checkmark.circle.fill", withConfiguration: .init(pointSize: 12, weight: .semibold))
    for v in [picture, name, check] as [NSView] { addSubview(v) }
    layer?.addSublayer(frameLayer)
    frameLayer.cornerRadius = 10
    setAccessibilityRole(.radioButton)
    setAccessibilityLabel("\(design.name) layout")
    heightAnchor.constraint(equalTo: widthAnchor, multiplier: 0.42, constant: 24).isActive = true
    restyle()
  }

  required init?(coder: NSCoder) { fatalError() }

  func refresh() { picture.refresh(); restyle() }

  private func restyle() {
    let accent = NSColor.controlAccentColor
    frameLayer.borderWidth = isChosen ? 2.5 : 0
    frameLayer.borderColor = accent.cgColor
    check.contentTintColor = accent
    check.isHidden = !isChosen
    setAccessibilityValue(isChosen ? 1 : 0)
  }

  override func layout() {
    super.layout()
    let ph = bounds.height - 24
    picture.frame = NSRect(x: 3, y: bounds.height - ph + 3, width: bounds.width - 6, height: ph - 6)
    frameLayer.frame = NSRect(x: 0, y: bounds.height - ph, width: bounds.width, height: ph)
    name.sizeToFit()
    name.setFrameOrigin(NSPoint(x: 4, y: 3))
    check.frame = NSRect(x: bounds.width - 20, y: 3, width: 16, height: 16)
  }

  override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
  override func mouseDown(with event: NSEvent) {}
  override func mouseUp(with event: NSEvent) {
    if bounds.contains(convert(event.locationInWindow, from: nil)) { sendAction(action, to: target) }
  }
  override func accessibilityPerformPress() -> Bool { sendAction(action, to: target) }
}

/// A round colour to choose.
final class ISABarSwatch: NSButton {
  let id: String
  private let colors: ISABarPalette
  var isChosen = false { didSet { needsDisplay = true } }

  init(id: String, name: String, palette: ISABarPalette, size: CGFloat = 30) {
    self.id = id
    colors = palette
    super.init(frame: .zero)
    title = ""
    isBordered = false
    toolTip = name
    setAccessibilityLabel(name)
    translatesAutoresizingMaskIntoConstraints = false
    widthAnchor.constraint(equalToConstant: size).isActive = true
    heightAnchor.constraint(equalToConstant: size).isActive = true
  }

  required init?(coder: NSCoder) { fatalError() }

  override func draw(_ dirtyRect: NSRect) {
    let r = bounds.insetBy(dx: bounds.width / 6, dy: bounds.width / 6)
    let disc = NSBezierPath(ovalIn: r)
    NSGradient(colors: [colors.light, colors.mid, colors.deep])?.draw(in: disc, angle: -45)
    NSColor.labelColor.withAlphaComponent(0.18).setStroke()
    disc.stroke()
    if isChosen {
      let ring = NSBezierPath(ovalIn: bounds.insetBy(dx: 1.5, dy: 1.5))
      ring.lineWidth = 2.5
      NSColor.controlAccentColor.setStroke()
      ring.stroke()
    }
  }
}

// MARK: - The editor

final class ISABarEditor: SettingsView {
  private let stack = NSStackView()
  private var cards: [ISABarCard] = []
  private let preview = ISABarPicture(layout: ISABarDesign.layout, moving: true)
  private let optionsTitle = NSTextField(labelWithString: "")
  private let optionsStack = NSStackView()
  private var swatches: [ISABarSwatch] = []
  private var shownLayout: ISABarLayout?
  private var cardsTimer: Timer?
  private(set) var mixer: ISABarMixer?
  private(set) var arranger: ISABarArranger?
  /// Brings each control up to date with the saved style.
  private var updaters: [(ISABarStyle) -> Void] = []
  private var observer: NSObjectProtocol?

  private var design: ISABarLayout { ISABarDesign.layout }
  /// The editor on screen (tests).
  static weak var current: ISABarEditor?

  override init(tag: Int) {
    super.init(tag: tag)
    translatesAutoresizingMaskIntoConstraints = false
    for s in [stack, optionsStack] {
      s.orientation = .vertical
      s.alignment = .leading
      s.spacing = 14
      s.translatesAutoresizingMaskIntoConstraints = false
    }
    addSubview(stack)
    let fill = stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12)
    fill.priority = .init(480)   // weaker than the window's own size, so the window can be any width
    NSLayoutConstraint.activate([
      stack.topAnchor.constraint(equalTo: topAnchor, constant: 4), stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
      // On a wide window the page keeps a comfortable width instead of stretching everything.
      stack.centerXAnchor.constraint(equalTo: centerXAnchor), stack.widthAnchor.constraint(lessThanOrEqualToConstant: 720),
      stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 12), fill,
    ])

    add(heading("Layout"))
    cards = ISABarLayout.allCases.map { l in
      let c = ISABarCard(l)
      c.target = self
      c.action = #selector(choose(_:))
      return c
    }
    let row = NSStackView(views: cards)
    row.distribution = .fillEqually
    row.spacing = 10
    add(row)
    optionsTitle.font = .systemFont(ofSize: 14, weight: .bold)
    optionsTitle.textColor = .secondaryLabelColor
    add(optionsTitle)
    preview.translatesAutoresizingMaskIntoConstraints = false
    let holder = NSView()
    holder.translatesAutoresizingMaskIntoConstraints = false
    holder.addSubview(preview)
    let wide = preview.widthAnchor.constraint(equalTo: holder.widthAnchor)
    wide.priority = .init(470)
    NSLayoutConstraint.activate([
      preview.topAnchor.constraint(equalTo: holder.topAnchor), preview.bottomAnchor.constraint(equalTo: holder.bottomAnchor),
      preview.centerXAnchor.constraint(equalTo: holder.centerXAnchor), preview.widthAnchor.constraint(lessThanOrEqualToConstant: 560), wide,
      preview.heightAnchor.constraint(equalTo: preview.widthAnchor, multiplier: 0.21),
    ])
    add(holder)
    add(optionsStack)
    ISABarEditor.current = self
    update()
    observer = NotificationCenter.default.addObserver(forName: .isaBarDesignChanged, object: nil, queue: .main) { [weak self] _ in self?.update() }
  }

  required init?(coder: NSCoder) { fatalError() }
  deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

  private func add(_ v: NSView) {
    stack.addArrangedSubview(v)
    v.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
  }

  private func heading(_ text: String) -> NSTextField {
    let t = NSTextField(labelWithString: text)
    t.font = .systemFont(ofSize: 14, weight: .bold)
    t.textColor = .secondaryLabelColor
    return t
  }

  @objc private func choose(_ sender: ISABarCard) { ISABarDesign.layout = sender.design }

  private func update() {
    cards.forEach { $0.isChosen = $0.design == design }
    // The small pictures catch up a moment later, so dragging a colour stays smooth.
    cardsTimer?.invalidate()
    cardsTimer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: false) { [weak self] _ in self?.cards.forEach { $0.refresh() } }
    if shownLayout != design {
      shownLayout = design
      optionsTitle.stringValue = "Customise the \(design.name.lowercased())"
      preview.set(design)
      buildOptions()
    } else { preview.refresh() }
    let style = ISABarDesign.current
    updaters.forEach { $0(style) }
  }

  // MARK: Rows

  private func box(_ title: String, _ rows: [NSView]) {
    let t = heading(title)
    optionsStack.addArrangedSubview(t)
    optionsStack.setCustomSpacing(8, after: t)
    let list = SettingsList.View()
    let inner = NSStackView()
    inner.orientation = .vertical
    inner.alignment = .leading
    inner.spacing = 0
    inner.translatesAutoresizingMaskIntoConstraints = false
    for (i, row) in rows.enumerated() {
      if i > 0 {
        let line = NSBox()
        line.boxType = .separator
        inner.addArrangedSubview(line)
        line.widthAnchor.constraint(equalTo: inner.widthAnchor, constant: -24).isActive = true
      }
      inner.addArrangedSubview(row)
      row.widthAnchor.constraint(equalTo: inner.widthAnchor, constant: -24).isActive = true
    }
    let host = list.contentView!
    host.addSubview(inner)
    inner.edgeInsets = NSEdgeInsets(top: 2, left: 12, bottom: 2, right: 12)
    NSLayoutConstraint.activate([
      inner.topAnchor.constraint(equalTo: host.topAnchor), inner.bottomAnchor.constraint(equalTo: host.bottomAnchor),
      inner.leadingAnchor.constraint(equalTo: host.leadingAnchor), inner.trailingAnchor.constraint(equalTo: host.trailingAnchor),
    ])
    optionsStack.addArrangedSubview(list)
    list.widthAnchor.constraint(equalTo: optionsStack.widthAnchor).isActive = true
  }

  private func row(_ title: String, detail: String? = nil, _ controls: [NSView], height: CGFloat = 40) -> NSView {
    let v = NSView()
    v.translatesAutoresizingMaskIntoConstraints = false
    let t = NSTextField(labelWithString: title)
    t.lineBreakMode = .byTruncatingTail
    let text = NSStackView(views: [t])
    text.orientation = .vertical
    text.alignment = .leading
    text.spacing = 1
    if let detail {
      let d = NSTextField(labelWithString: detail)
      d.font = .systemFont(ofSize: 11)
      d.textColor = .secondaryLabelColor
      d.lineBreakMode = .byTruncatingTail
      d.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
      text.addArrangedSubview(d)
    }
    let right = NSStackView(views: controls)
    right.spacing = 8
    right.setContentHuggingPriority(.required, for: .horizontal)
    for s in [text, right] { s.translatesAutoresizingMaskIntoConstraints = false; v.addSubview(s) }
    NSLayoutConstraint.activate([
      v.heightAnchor.constraint(greaterThanOrEqualToConstant: detail == nil ? height : 48),
      text.leadingAnchor.constraint(equalTo: v.leadingAnchor), text.centerYAnchor.constraint(equalTo: v.centerYAnchor),
      right.trailingAnchor.constraint(equalTo: v.trailingAnchor), right.centerYAnchor.constraint(equalTo: v.centerYAnchor),
      right.leadingAnchor.constraint(greaterThanOrEqualTo: text.trailingAnchor, constant: 10),
    ])
    return v
  }

  private func slider(_ title: String, _ range: ClosedRange<Double>, _ path: WritableKeyPath<ISABarStyle, Double>, off: Bool = false) -> NSView {
    let s = ISABarActionSlider(value: ISABarDesign.current[keyPath: path], minValue: range.lowerBound, maxValue: range.upperBound, target: nil, action: nil)
    s.isContinuous = true
    s.controlSize = .small
    s.setAccessibilityLabel(title)
    s.widthAnchor.constraint(equalToConstant: 170).isActive = true
    let value = NSTextField(labelWithString: "")
    value.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    value.textColor = .secondaryLabelColor
    value.alignment = .right
    value.widthAnchor.constraint(equalToConstant: 44).isActive = true
    let own = design
    s.changed = { v in
      // Whole 5 % steps: easy to get back to 100 %.
      ISABarDesign.edit(own) { $0[keyPath: path] = min(range.upperBound, max(range.lowerBound, (v * 20).rounded() / 20)) }
    }
    updaters.append { style in
      let v = style[keyPath: path]
      if abs(s.doubleValue - v) > 0.026 { s.doubleValue = v }
      value.stringValue = off && v < 0.01 ? "Off" : "\(Int((v * 100).rounded()))%"
    }
    return row(title, [s, value])
  }

  private func toggle(_ title: String, detail: String? = nil, _ path: WritableKeyPath<ISABarStyle, Bool>) -> NSView {
    let sw = ISABarActionSwitch()
    sw.controlSize = .small
    sw.setAccessibilityLabel(title)
    let own = design
    sw.changed = { on in ISABarDesign.edit(own) { $0[keyPath: path] = on } }
    updaters.append { sw.state = $0[keyPath: path] ? .on : .off }
    return row(title, detail: detail, [sw])
  }

  private func buildOptions() {
    updaters = []
    swatches = []
    optionsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
    if optionsStack.superview === stack, optionsStack.constraints.isEmpty { optionsStack.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
    let own = design

    // Colour and theme
    var palettes = ISABarPalette.presets
    if own.hasTitleRow { palettes[0].palette = .brightBlue }
    swatches = palettes.map { p in
      let b = ISABarSwatch(id: p.id, name: p.name, palette: p.palette)
      b.target = self
      b.action = #selector(pickAccent(_:))
      return b
    }
    let swatchRow = NSStackView(views: swatches)
    swatchRow.spacing = 2
    updaters.append { [weak self] style in self?.swatches.forEach { $0.isChosen = $0.id == style.accent } }

    let mixer = ISABarMixer(design: own)
    self.mixer = mixer
    updaters.append { [weak mixer] in mixer?.show($0) }

    let theme = ISABarActionPopUp()
    theme.addItems(withTitles: ISABarTheme.allCases.map(\.name))
    theme.changed = { i in ISABarDesign.edit(own) { $0.theme = ISABarTheme.allCases[i].rawValue } }
    updaters.append { theme.selectItem(at: ISABarTheme.allCases.firstIndex(of: $0.themeValue) ?? 0) }

    let everywhere = ISABarActionButton(title: "Use in all layouts", target: nil, action: nil)
    everywhere.bezelStyle = .rounded
    everywhere.controlSize = .small
    everywhere.changed = {
      let from = ISABarDesign.style(own)
      for l in ISABarLayout.allCases where l != own { ISABarDesign.edit(l) { $0.takeColours(from: from) } }
    }
    updaters.append { style in
      everywhere.isEnabled = ISABarLayout.allCases.contains { l in
        var s = ISABarDesign.style(l)
        let before = s
        s.takeColours(from: style)
        return s != before
      }
    }

    box("Colour and theme", [
      row("Colour", [swatchRow]),
      mixer,
      row("Theme", [theme]),
      slider(own.hasTitleRow ? "Dark fade and box strength" : "Panel strength", ISABarStyle.backgroundRange, \.background),
      slider("Glow", ISABarStyle.glowRange, \.glow, off: true),
      toggle("Moving light", detail: own.hasTitleRow ? "Light running along the seek bar" : "Light running along the seek bar and the panel's edge", \.movingLight),
      row("Same look everywhere", detail: "Use this colour and theme in all four layouts", [everywhere]),
    ])

    // Sizes
    var sizes = [slider("Whole bar", ISABarStyle.sizeRange, \.size), slider("Buttons", ISABarStyle.buttonRange, \.buttonSize),
                 slider("Play button", ISABarStyle.playRange, \.playSize), slider("Seek bar thickness", ISABarStyle.seekRange, \.seekThickness)]
    if !own.hasTitleRow { sizes.append(slider("Bar width", ISABarStyle.widthRange, \.barWidth)) }
    sizes.append(slider("Volume slider length", ISABarStyle.volumeRange, \.volumeLength))
    sizes.append(slider("Distance from the bottom", ISABarStyle.gapRange, \.bottomGap))
    sizes.append(slider("Rounded corners", 0...1, \.roundness, off: true))
    // Buttons
    let arranger = ISABarArranger(design: own, style: ISABarDesign.current)
    self.arranger = arranger
    arranger.edit = { change in ISABarDesign.edit(own, change) }
    updaters.append { [weak arranger] in arranger?.show($0) }
    let note = NSTextField(wrappingLabelWithString: "Drag the buttons into the order you like, also from one side to the other. Play, the skips and the volume are always there. In a narrow window the bar leaves out buttons that don't fit. A right click on the bar opens the quick settings.")
    note.font = .systemFont(ofSize: 11)
    note.textColor = .secondaryLabelColor
    note.isSelectable = false
    let buttons = NSStackView(views: [arranger, note])
    buttons.orientation = .vertical
    buttons.alignment = .leading
    buttons.spacing = 4
    buttons.edgeInsets = NSEdgeInsets(top: 4, left: 0, bottom: 10, right: 0)
    buttons.translatesAutoresizingMaskIntoConstraints = false
    arranger.widthAnchor.constraint(equalTo: buttons.widthAnchor).isActive = true
    note.widthAnchor.constraint(equalTo: buttons.widthAnchor).isActive = true
    box("Buttons", [buttons])

    box("Size and shape", sizes)

    // What it shows
    var shows: [NSView] = []
    if own == .panel { shows.append(toggle("Names under the buttons", \.labels)) }
    if own.hasTitleRow {
      shows += [toggle("Film name", \.title), toggle("Badges", detail: "4K, Dolby Vision, 5.1 …", \.badges),
                toggle("Ends at", detail: "The time the film will finish", \.endsAt)]
    }
    shows += [toggle("Chapters on the seek bar", \.chapters), toggle("Volume slider", \.volumeSlider),
              toggle("Big buttons in the middle of the picture", detail: "Back, play and forward", \.centreButtons)]
    box("Show", shows)

    box("Behaviour", behaviour())

    let reset = ISABarActionButton(title: "Reset the \(own.name.lowercased())", target: nil, action: nil)
    reset.bezelStyle = .rounded
    reset.changed = { ISABarDesign.reset(own) }
    optionsStack.addArrangedSubview(reset)
    updaters.append { reset.isEnabled = $0 != ISABarStyle(for: own) }
  }

  @objc private func pickAccent(_ sender: ISABarSwatch) { ISABarDesign.edit { $0.accent = sender.id } }

  /// How the bar works. Except for the subtitles these count for every layout.
  private func behaviour() -> [NSView] {
    typealias C = ISACenterControls
    let d = UserDefaults.standard
    func bars(_ act: (ISAControlBar) -> Void) { PlayerCore.playerCores.compactMap { $0.mainWindow?.isaControlBar }.forEach(act) }

    func popUp(_ name: String, _ changed: @escaping (Int) -> Void) -> ISABarActionPopUp {
      let p = ISABarActionPopUp()
      p.setAccessibilityLabel(name)
      p.changed = changed
      return p
    }

    // Seconds the bar stays after the mouse stops; a time set elsewhere is listed too.
    var delays: [Float] = [1, 2, 3, 5, 10]
    let delayNow = Preference.float(for: .controlBarAutoHideTimeout)
    if !delays.contains(delayNow) { delays = (delays + [delayNow]).sorted() }
    let hide = popUp("Hide the bar after") { i in
      Preference.set(i < delays.count, for: .enableControlBarAutoHide)
      if i < delays.count { Preference.set(delays[i], for: .controlBarAutoHideTimeout) }
    }
    hide.addItems(withTitles: delays.map { String(format: "%g second%@", $0, $0 == 1 ? "" : "s") } + ["Never"])

    let skip = popUp("Skip length") { i in C.skipSeconds = C.skipChoices[i]; bars { $0.skipSettingsChanged() } }
    skip.addItems(withTitles: C.skipChoices.map { "\(Int($0)) seconds" })

    let time = popUp("Time on the right") { i in
      d.set(i == 0, forKey: "isaShowRemainingTime")
      bars { $0.refresh() }
    }
    time.addItems(withTitles: ["Time left", "Length of the film"])

    let size = popUp("Size of the middle buttons") { i in C.sizeFactor = C.sizeChoices[i].value; bars { $0.skipSettingsChanged() } }
    size.addItems(withTitles: C.sizeChoices.map(\.name))

    let preview = popUp("Preview over the seek bar") { i in d.set(ISAControlBar.previewSizes[i].value, forKey: "isaPreviewSize") }
    preview.addItems(withTitles: ISAControlBar.previewSizes.map(\.name))

    updaters.append { style in
      preview.selectItem(at: ISAControlBar.previewSizes.firstIndex { $0.value == ISAControlBar.previewSize } ?? 1)
      hide.selectItem(at: Preference.bool(for: .enableControlBarAutoHide) ? delays.firstIndex(of: Preference.float(for: .controlBarAutoHideTimeout)) ?? 0 : delays.count)
      skip.selectItem(at: C.skipChoices.firstIndex(of: C.skipSeconds) ?? 2)
      time.selectItem(at: d.object(forKey: "isaShowRemainingTime") as? Bool ?? true ? 0 : 1)
      size.selectItem(at: C.sizeChoices.firstIndex { $0.value == C.sizeFactor } ?? 1)
      size.isEnabled = style.centreButtons
    }
    return [
      row("Hide the bar after", detail: "Once the mouse stops moving, in every layout", [hide]),
      row("Skip length", detail: "Back and forward buttons, in every layout", [skip]),
      row("Time on the right", detail: "A click on the time switches it too", [time]),
      row("Preview over the seek bar", detail: "Size of the picture, in every layout", [preview]),
      toggle("Subtitles above the bar", detail: "They move up while the bar shows", \.liftSubtitles),
      row("Size of the middle buttons", detail: "When the big buttons are on", [size]),
    ]
  }
}

// MARK: - Controls that call a closure

final class ISABarActionSlider: NSSlider {
  var changed: ((Double) -> Void)? { didSet { target = self; action = #selector(act) } }
  @objc private func act() { changed?(doubleValue) }
  // The page scrolls; the wheel must not change a slider on the way.
  override func scrollWheel(with event: NSEvent) { nextResponder?.scrollWheel(with: event) }
}

final class ISABarActionSwitch: NSSwitch {
  var changed: ((Bool) -> Void)? { didSet { target = self; action = #selector(act) } }
  @objc private func act() { changed?(state == .on) }
}

final class ISABarActionPopUp: NSPopUpButton {
  var changed: ((Int) -> Void)? { didSet { target = self; action = #selector(act) } }
  @objc private func act() { changed?(indexOfSelectedItem) }
}

final class ISABarActionButton: NSButton {
  var changed: (() -> Void)? { didSet { target = self; action = #selector(act) } }
  @objc private func act() { changed?() }
}
