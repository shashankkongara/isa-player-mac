//
//  SettingsPageIcon.swift
//  ISA Player
//
//  Settings > App Icon: a picture of every icon in ISAAppIcon, and under them everything that can be changed about the chosen one
//  (ISAIconStyle). A click or a change is on the app's icon at once.
//

import Cocoa

final class SettingsPageIcon: SettingsPage {
  override var identifier: String { "appicon" }
  override var title: String { "App Icon" }
  override var image: NSImage { .sf("app.gift", withConfiguration: symbolConfiguration) ?? .sf("diamond", withConfiguration: symbolConfiguration)! }
  override var localizationTable: String { "SettingsUILocalizable" }
  override var showSubSections: Bool { false }
  override func content() -> [SettingsSection] { sections { section { ISAIconPickerContainer() } } }
}

private final class ISAIconPickerContainer: SettingsContainer {
  lazy var itemID = SettingsContainerUUID.next()
  func makeView() -> NSView { ISAIconPicker(tag: itemID) }
  func registerSearchEntry(context: SettingsSearch.Context) {
    for name in ["App icon", "Dock icon", "Gem icons", "Eclipse icons", "App icon colour", "App icon glow", "App icon background", "Dock icon animation"] { context.add(itemID, name, isMain: true) }
  }
}

// MARK: - One icon

private final class ISAIconTile: NSControl {
  let icon: ISAAppIcon
  private let picture = NSImageView()
  private let name = NSTextField(labelWithString: "")
  private let ring = CALayer()
  private var hovered = false { didSet { restyle() } }
  var isChosen = false { didSet { restyle() } }

  init(_ icon: ISAAppIcon) {
    self.icon = icon
    super.init(frame: .zero)
    wantsLayer = true
    ring.cornerRadius = 14
    layer?.addSublayer(ring)
    picture.imageScaling = .scaleProportionallyUpOrDown
    name.stringValue = icon.name
    name.alignment = .center
    name.font = .systemFont(ofSize: 12)
    name.lineBreakMode = .byTruncatingTail
    addSubview(picture)
    addSubview(name)
    setAccessibilityElement(true)
    setAccessibilityRole(.radioButton)
    setAccessibilityLabel("\(icon.name) app icon")
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    refresh()
    restyle()
  }

  private var shown: ISAIconStyle?
  /// Draws the picture again if the user changed the icon.
  func refresh() {
    let s = icon.style.still
    guard s != shown else { return }
    shown = s
    icon.thumbnail(size: 128) { [weak self] i in if self?.shown == s { self?.picture.image = i } }
  }

  required init?(coder: NSCoder) { fatalError() }

  func restyle() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    ring.borderWidth = isChosen ? 2.5 : 0
    ring.borderColor = ISASkin.accent.cgColor
    ring.backgroundColor = NSColor.white.withAlphaComponent(isChosen ? 0.07 : hovered ? 0.05 : 0).cgColor
    CATransaction.commit()
    name.textColor = isChosen ? ISASkin.accent : .labelColor
    name.font = .systemFont(ofSize: 12, weight: isChosen ? .semibold : .regular)
    setAccessibilityValue(isChosen ? 1 : 0)
  }

  override func layout() {
    super.layout()
    let side = bounds.width - 12
    ring.frame = bounds
    picture.frame = NSRect(x: 6, y: bounds.height - side - 4, width: side, height: side)
    name.frame = NSRect(x: 4, y: 7, width: bounds.width - 8, height: 16)
  }

  override var acceptsFirstResponder: Bool { true }
  override var focusRingMaskBounds: NSRect { bounds }
  override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: 14, yRadius: 14).fill() }
  override func keyDown(with event: NSEvent) {
    if event.charactersIgnoringModifiers == " " { sendAction(action, to: target) } else { super.keyDown(with: event) }
  }
  override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
  override func mouseEntered(with event: NSEvent) { hovered = true }
  override func mouseExited(with event: NSEvent) { hovered = false }
  override func mouseDown(with event: NSEvent) {}
  override func mouseUp(with event: NSEvent) {
    if bounds.contains(convert(event.locationInWindow, from: nil)) { sendAction(action, to: target) }
  }
  override func accessibilityPerformPress() -> Bool { sendAction(action, to: target) }
}

/// Places the tiles in as many columns as fit.
private final class ISAIconGrid: NSView {
  let tiles: [ISAIconTile]
  private var height: NSLayoutConstraint!

  init(_ tiles: [ISAIconTile]) {
    self.tiles = tiles
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    tiles.forEach(addSubview)
    height = heightAnchor.constraint(equalToConstant: 100)
    height.isActive = true
  }

  required init?(coder: NSCoder) { fatalError() }
  override var isFlipped: Bool { true }

  override func layout() {
    super.layout()
    let gap: CGFloat = 8, columns = max(3, floor((bounds.width + gap) / (98 + gap)))
    let w = min(148, floor((bounds.width - gap * (columns - 1)) / columns)), h = w + 20
    for (i, t) in tiles.enumerated() {
      t.frame = NSRect(x: CGFloat(i % Int(columns)) * (w + gap), y: CGFloat(i / Int(columns)) * (h + gap), width: w, height: h)
    }
    let all = ceil(CGFloat(tiles.count) / columns) * (h + gap) - gap
    if abs(height.constant - all) > 0.5 { height.constant = all }
  }
}

// MARK: - The page

private final class ISAIconPicker: SettingsView {
  private var tiles: [ISAIconTile] = []
  private var tilesTimer: Timer?
  private let editor = ISAIconEditor()
  private var observers: [NSObjectProtocol] = []

  override init(tag: Int) {
    super.init(tag: tag)
    translatesAutoresizingMaskIntoConstraints = false
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 10
    stack.translatesAutoresizingMaskIntoConstraints = false
    addSubview(stack)
    let fill = stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12)
    fill.priority = .init(480)   // weaker than the window's own size, so the window can be any width
    NSLayoutConstraint.activate([
      stack.topAnchor.constraint(equalTo: topAnchor, constant: 4), stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
      stack.centerXAnchor.constraint(equalTo: centerXAnchor), stack.widthAnchor.constraint(lessThanOrEqualToConstant: 1200),
      stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 12), fill,
    ])
    func add(_ v: NSView, after space: CGFloat? = nil) {
      stack.addArrangedSubview(v)
      v.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
      if let space { stack.setCustomSpacing(space, after: v) }
    }
    let about = NSTextField(wrappingLabelWithString: "Click an icon to use it in the Dock and Finder, then make it your own below. Every icon keeps its own changes.")
    about.font = .systemFont(ofSize: 12)
    about.textColor = .secondaryLabelColor
    about.isSelectable = false
    about.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    add(about, after: 16)
    for (title, icons) in [("Gem", ISAAppIcon.gems), ("Eclipse", ISAAppIcon.eclipses)] {
      let t = NSTextField(labelWithString: title)
      t.font = .systemFont(ofSize: 14, weight: .bold)
      t.textColor = ISASkin.soft
      add(t)
      let grid = ISAIconGrid(icons.map { ISAIconTile($0) })
      grid.tiles.forEach { $0.target = self; $0.action = #selector(choose(_:)) }
      tiles += grid.tiles
      add(grid, after: 20)
    }
    add(editor)
    update()
    for n in [Notification.Name.isaAppIconChanged, .isaThemeChanged] {
      observers.append(NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.update() })
    }
  }

  required init?(coder: NSCoder) { fatalError() }
  deinit { observers.forEach(NotificationCenter.default.removeObserver) }

  @objc private func choose(_ sender: ISAIconTile) { ISAAppIcon.choose(sender.icon) }

  private func update() {
    let now = ISAAppIcon.current
    tiles.forEach { $0.isChosen = $0.icon == now }
    editor.show(now)
    tilesTimer?.invalidate()
    tilesTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: false) { [weak self] _ in self?.tiles.forEach { $0.refresh() } }
  }
}

// MARK: - Making it your own

/// The large picture of the chosen icon; it moves when the icon does.
final class ISAIconPreview: NSImageView {
  private var icon: ISAAppIcon?
  private var style: ISAIconStyle?
  private var still: NSImage?
  private var busy = false
  private var moving = false

  var isOnScreen: Bool { window?.isVisible == true && window?.occlusionState.contains(.visible) == true && !visibleRect.isEmpty }

  func show(_ i: ISAAppIcon) {
    icon = i
    moving = moving && !i.style.moves.isEmpty
    draw()
  }

  /// One drawing at a time, always of the newest look, so a slider stays smooth.
  private func draw() {
    guard let icon, !busy, style != icon.style.still || still == nil || shownID != icon.id else { return }
    let s = icon.style.still
    (style, shownID, busy) = (s, icon.id, true)
    icon.thumbnail(size: 176) { [weak self] image in
      guard let self else { return }
      self.busy = false
      self.still = image
      // While a slider moves, the still picture is ahead of the animation.
      self.image = image
      self.draw()
    }
  }
  private var shownID = ""

  func show(_ frame: NSImage) { image = frame; moving = true }
  func rest() { if moving { moving = false; image = still } }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window != nil { ISAIconMotion.shared.preview = self } else if ISAIconMotion.shared.preview === self { ISAIconMotion.shared.preview = nil }
  }
}

/// A strip of all the colours a colour slider gives, under it.
private final class ISAIconSpectrum: NSView {
  var colours: [NSColor] = [] { didSet { needsDisplay = true } }
  override func draw(_ dirtyRect: NSRect) {
    let r = bounds.insetBy(dx: 6, dy: 0)
    NSGradient(colors: colours)?.draw(in: NSBezierPath(roundedRect: r, xRadius: r.height / 2, yRadius: r.height / 2), angle: 0)
  }
}

private final class ISAIconEditor: NSView {
  private let preview = ISAIconPreview()
  private let title = NSTextField(labelWithString: "")
  private let options = NSStackView()
  private let reset = ISABarActionButton(title: "Back to the original", target: nil, action: nil)
  private var previewTop: NSLayoutConstraint!
  private var updaters: [(ISAIconStyle) -> Void] = []
  private var icon = ISAAppIcon.current
  private var art: ISAIconArt?
  private var built = false
  private var scrolled: NSObjectProtocol?

  init() {
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    options.orientation = .vertical
    options.alignment = .leading
    options.spacing = 14
    title.font = .systemFont(ofSize: 14, weight: .bold)
    title.textColor = ISASkin.soft
    reset.bezelStyle = .rounded
    reset.controlSize = .small
    reset.changed = { ISAAppIcon.current.edit { $0 = ISAIconStyle() } }
    preview.imageScaling = .scaleProportionallyUpOrDown
    preview.setAccessibilityLabel("Your icon")
    for v in [title, options, preview, reset] as [NSView] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
    previewTop = preview.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 6)
    NSLayoutConstraint.activate([
      title.topAnchor.constraint(equalTo: topAnchor), title.leadingAnchor.constraint(equalTo: leadingAnchor), title.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
      previewTop, preview.leadingAnchor.constraint(equalTo: leadingAnchor), preview.widthAnchor.constraint(equalToConstant: 176), preview.heightAnchor.constraint(equalToConstant: 176),
      reset.topAnchor.constraint(equalTo: preview.bottomAnchor, constant: 8), reset.centerXAnchor.constraint(equalTo: preview.centerXAnchor),
      options.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 10), options.leadingAnchor.constraint(equalTo: preview.trailingAnchor, constant: 18),
      options.trailingAnchor.constraint(equalTo: trailingAnchor), options.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }

  required init?(coder: NSCoder) { fatalError() }
  deinit { if let scrolled { NotificationCenter.default.removeObserver(scrolled) } }

  /// The picture stays in sight while the page scrolls past its controls.
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if let scrolled { NotificationCenter.default.removeObserver(scrolled); self.scrolled = nil }
    guard let clip = enclosingScrollView?.contentView else { return }
    clip.postsBoundsChangedNotifications = true
    scrolled = NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification, object: clip, queue: .main) { [weak self] _ in self?.follow() }
  }

  private func follow() {
    let seen = visibleRect, above = isFlipped ? seen.minY : bounds.height - seen.maxY
    let most = max(6, options.frame.height - 176 - 34), y = min(most, max(6, above - title.frame.height + 44))
    if abs(previewTop.constant - y) > 0.5 { previewTop.constant = above > 20 ? y : 6 }
  }

  func show(_ i: ISAAppIcon) {
    if i != icon || !built {
      icon = i
      art = ISAIconArt(id: i.id)
      if !built { build(); built = true }
      title.stringValue = "Make \(i.name) your own"
    }
    preview.show(i)
    let s = i.style
    updaters.forEach { $0(s) }
    reset.isEnabled = s != ISAIconStyle()
  }

  // MARK: Rows

  private func build() {
    let percent = { (v: Double) in "\(Int((v * 100).rounded()))%" }, degrees = { (v: Double) in "\(Int(v.rounded()))°" }
    box("Colour", [
      slider("Colour", -180...180, 1, degrees, get: { s, _ in s.hue }, set: { $0.hue = $1 }, spectrum: { s, x in (x, s) }),
      slider("Vividness", 0...1.6, 0.05, percent, get: { s, _ in s.vivid }, set: { $0.vivid = $1 }),
      slider("Brightness", -1...1, 0.05, { v in v == 0 ? "0" : String(format: "%+d", Int((v * 100).rounded())) }, get: { s, _ in s.bright }, set: { $0.bright = $1 }),
      background(),
    ])
    box("Glow and light", [
      slider("Glow", 0...2, 0.05, { $0 < 0.01 ? "Off" : percent($0) }, get: { s, a in s.glow ?? a?.glowStrength ?? 1 }, set: { $0.glow = $1 }),
      slider("Glow colour", -180...180, 1, degrees, get: { s, _ in s.glowHue }, set: { $0.glowHue = $1 }, spectrum: { s, x in (s.hue + x, s) }),
      slider("Light", 0...1.5, 0.05, { $0 < 0.01 ? "Off" : percent($0) }, get: { s, a in s.light ?? a?.lightStrength ?? 0 }, set: { $0.light = $1 }),
      slider("Where the light is", 0...1, 0.01, percent, get: { s, a in s.spot ?? a?.spot ?? 0 }, set: { $0.spot = $1 }),
    ])
    box("Shape", [
      slider("Size", 0.7...1.2, 0.01, percent, get: { s, _ in s.size }, set: { $0.size = $1 }),
      slider("Tilt", -30...30, 1, degrees, get: { s, _ in s.tilt }, set: { $0.tilt = $1 }),
    ])
    let when = ISABarActionPopUp()
    when.addItems(withTitles: ["All the time", "On opening, play and pause"])
    when.controlSize = .small
    when.changed = { i in ISAAppIcon.current.edit { $0.always = i == 0 } }
    updaters.append { when.selectItem(at: $0.always ? 0 : 1); when.isEnabled = !$0.moves.isEmpty }
    box("Animation in the Dock", ISAIconMove.allCases.map(toggle) + [
      slider("Speed", 0...1, 0.05, { String(format: "%.1f s", ISAIconMotion.seconds($0)) }, get: { s, _ in s.speed }, set: { $0.speed = $1 }),
      row("When", [when]),
    ])
    let note = NSTextField(wrappingLabelWithString: "The icon moves while ISA Player is open and the Dock can be seen. macOS always shows the icon of a closed app still, and Reduce Motion stops it.")
    note.font = .systemFont(ofSize: 11)
    note.textColor = .secondaryLabelColor
    note.isSelectable = false
    note.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    options.addArrangedSubview(note)
    note.widthAnchor.constraint(equalTo: options.widthAnchor).isActive = true
  }

  private func box(_ name: String, _ rows: [NSView]) {
    let t = NSTextField(labelWithString: name)
    t.font = .systemFont(ofSize: 13, weight: .semibold)
    t.textColor = ISASkin.soft
    options.addArrangedSubview(t)
    options.setCustomSpacing(6, after: t)
    let list = SettingsList.View(), inner = NSStackView(), host = list.contentView!
    inner.orientation = .vertical
    inner.alignment = .leading
    inner.spacing = 0
    inner.edgeInsets = NSEdgeInsets(top: 2, left: 12, bottom: 2, right: 12)
    inner.translatesAutoresizingMaskIntoConstraints = false
    for (i, r) in rows.enumerated() {
      if i > 0 {
        let line = NSBox()
        line.boxType = .separator
        inner.addArrangedSubview(line)
        line.widthAnchor.constraint(equalTo: inner.widthAnchor, constant: -24).isActive = true
      }
      inner.addArrangedSubview(r)
      r.widthAnchor.constraint(equalTo: inner.widthAnchor, constant: -24).isActive = true
    }
    host.addSubview(inner)
    NSLayoutConstraint.activate([
      inner.topAnchor.constraint(equalTo: host.topAnchor), inner.bottomAnchor.constraint(equalTo: host.bottomAnchor),
      inner.leadingAnchor.constraint(equalTo: host.leadingAnchor), inner.trailingAnchor.constraint(equalTo: host.trailingAnchor),
    ])
    options.addArrangedSubview(list)
    list.widthAnchor.constraint(equalTo: options.widthAnchor).isActive = true
  }

  /// `labelWidth`: keeps the sliders in one line where the page is narrow.
  private func row(_ name: String, detail: String? = nil, labelWidth: CGFloat = 0, _ controls: [NSView]) -> NSView {
    let v = NSView(), t = NSTextField(labelWithString: name), text = NSStackView(views: [t]), right = NSStackView(views: controls)
    v.translatesAutoresizingMaskIntoConstraints = false
    t.lineBreakMode = .byTruncatingTail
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
    right.spacing = 8
    right.setContentHuggingPriority(.required, for: .horizontal)
    for s in [text, right] { s.translatesAutoresizingMaskIntoConstraints = false; v.addSubview(s) }
    NSLayoutConstraint.activate([
      v.heightAnchor.constraint(greaterThanOrEqualToConstant: detail == nil ? 38 : 46),
      text.widthAnchor.constraint(greaterThanOrEqualToConstant: labelWidth),
      text.leadingAnchor.constraint(equalTo: v.leadingAnchor), text.centerYAnchor.constraint(equalTo: v.centerYAnchor),
      right.trailingAnchor.constraint(equalTo: v.trailingAnchor), right.centerYAnchor.constraint(equalTo: v.centerYAnchor),
      right.leadingAnchor.constraint(greaterThanOrEqualTo: text.trailingAnchor, constant: 10),
    ])
    return v
  }

  /// `spectrum`: for a colour slider, the turn round the wheel at the place x.
  private func slider(_ name: String, _ range: ClosedRange<Double>, _ step: Double, _ text: @escaping (Double) -> String,
                      get: @escaping (ISAIconStyle, ISAIconArt?) -> Double, set: @escaping (inout ISAIconStyle, Double) -> Void,
                      spectrum: ((ISAIconStyle, Double) -> (Double, ISAIconStyle))? = nil) -> NSView {
    let s = ISABarActionSlider(value: range.lowerBound, minValue: range.lowerBound, maxValue: range.upperBound, target: nil, action: nil)
    s.isContinuous = true
    s.controlSize = .small
    s.setAccessibilityLabel(name)
    let wide = s.widthAnchor.constraint(equalToConstant: 190)
    wide.priority = .init(470)
    NSLayoutConstraint.activate([wide, s.widthAnchor.constraint(greaterThanOrEqualToConstant: 80), s.widthAnchor.constraint(lessThanOrEqualToConstant: 190)])
    let value = NSTextField(labelWithString: "")
    value.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    value.textColor = .secondaryLabelColor
    value.alignment = .right
    value.widthAnchor.constraint(equalToConstant: 44).isActive = true
    s.changed = { v in ISAAppIcon.current.edit { set(&$0, min(range.upperBound, max(range.lowerBound, (v / step).rounded() * step))) } }
    updaters.append { [weak self] style in
      let v = get(style, self?.art)
      if abs(s.doubleValue - v) > step * 0.51 { s.doubleValue = v }
      value.stringValue = text(v)
    }
    var control: NSView = s
    if let spectrum {
      let strip = ISAIconSpectrum()
      strip.translatesAutoresizingMaskIntoConstraints = false
      strip.heightAnchor.constraint(equalToConstant: 4).isActive = true
      let both = NSStackView(views: [s, strip])
      both.orientation = .vertical
      both.spacing = 1
      strip.widthAnchor.constraint(equalTo: s.widthAnchor).isActive = true
      updaters.append { [weak self] style in
        let from = self?.art?.accent ?? "#ff5fa8"
        strip.colours = stride(from: range.lowerBound, through: range.upperBound, by: 30).compactMap { x in
          let (turn, look) = spectrum(style, x)
          return ISABarPalette.hex(ISAIconColour.turn(hex: from, hue: turn, vivid: max(0.6, look.vivid), bright: look.bright))
        }
      }
      control = both
    }
    return row(name, labelWidth: 112, [control, value])
  }

  private func toggle(_ m: ISAIconMove) -> NSView {
    let sw = ISABarActionSwitch()
    sw.controlSize = .small
    sw.setAccessibilityLabel(m.name)
    sw.changed = { on in
      let had = ISAAppIcon.current.style.moves
      ISAAppIcon.current.edit { $0.moves = ISAIconMove.allCases.map(\.rawValue).filter { x in x == m.rawValue ? on : had.contains(x) } }
    }
    updaters.append { sw.state = $0.moves.contains(m.rawValue) ? .on : .off }
    return row(m.name, detail: m.about, [sw])
  }

  private func background() -> NSView {
    let own = ISABarActionPopUp(), well = ISABarActionWell()
    let choices: [(String, String?)] = [("As designed", nil), ("Black", "0A0A0D"), ("Midnight", "14204A"), ("Plum", "3A1048"), ("White", "F2F2F6"), ("Own colour", "")]
    own.controlSize = .small
    own.addItems(withTitles: choices.map(\.0))
    own.setAccessibilityLabel("Background")
    well.setAccessibilityLabel("Background colour")
    if #available(macOS 14.0, *) { well.supportsAlpha = false }
    own.changed = { i in ISAAppIcon.current.edit { $0.background = choices[i].1 == "" ? ISABarPalette.hexString(well.color) : choices[i].1 } }
    well.changed = { c in ISAAppIcon.current.edit { $0.background = ISABarPalette.hexString(c) } }
    updaters.append { style in
      well.isHidden = style.background == nil
      own.selectItem(at: style.background == nil ? 0 : choices.firstIndex { $0.1 == style.background } ?? choices.count - 1)
      if let c = style.background.flatMap({ ISABarPalette.hex($0) }), ISABarPalette.hexString(well.color) != style.background { well.color = c }
    }
    return row("Background", [own, well])
  }
}
