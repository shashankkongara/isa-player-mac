//
//  SettingsPageIcon.swift
//  ISA Player
//
//  Settings > App Icon: a picture of every icon in ISAAppIcon; a click changes the app's icon at once.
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
    for name in ["App icon", "Dock icon", "Gem icons", "Eclipse icons"] { context.add(itemID, name, isMain: true) }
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
    icon.thumbnail(size: 128) { [weak self] in self?.picture.image = $0 }
    restyle()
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
    let gap: CGFloat = 8, columns = max(3, floor((bounds.width + gap) / (112 + gap)))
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
    let about = NSTextField(wrappingLabelWithString: "Click an icon to use it in the Dock and Finder. It changes right away, and nothing else in the player does.")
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
  }
}
