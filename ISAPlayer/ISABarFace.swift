//
//  ISABarFace.swift
//  ISA Player
//
//  Draws the playback bar in one of its four layouts (see ISABarDesign). It knows nothing about the
//  player: ISAControlBar gives it a State to show and connects the buttons. The Settings page shows
//  the same view with sample values, so its pictures are always the real thing.
//
//  All measurements are those of the approved designs, drawn for a window 1440 points wide; `s`
//  scales them to the window. y runs upwards from the bottom edge.
//

import Cocoa

final class ISABarFace: NSView {

  struct State: Equatable {
    var paused = true
    var position = 0.0          // 0…1
    var buffered = 0.0
    var chapters: [Double] = []
    var elapsed = "0:00"
    var remaining = "0:00"
    var volume = 0.7
    var muted = false
    var hasAudio = true
    var audioName = "–"
    var subtitleName = "Off"
    var subtitlesOn = false
    var speed = "1×"
    var speedChanged = false
    var filled = false
    var zoom: String?
    var fullScreen = false
    var pip = false
    var hasNext = true
    var title = ""
    var subtitle = ""
    var badges: [String] = []
    var endsAt = ""
    var skip = 15
    /// Favorite scenes to show, and the start of one being marked: 0…1.
    var scenes: [ClosedRange<Double>] = []
    var openScene: Double?
    /// A scene has a start and no end yet.
    var marking = false
  }

  private(set) var design: ISABarLayout
  private(set) var style: ISABarStyle
  private(set) var state = State()
  /// Fixed scale (the pictures in Settings); nil = from the width.
  var fixedScale: CGFloat?
  /// Show the moving lights (off in the small pictures).
  var allowsMotion = true

  let seekBar = ISABarSlider()
  let volumeSlider = ISABarSlider()
  let playButton = ISABarButton(.play, tip: "Play", key: "Space")
  let backButton = ISABarButton(.back(15), tip: "Back 15 seconds")
  let forwardButton = ISABarButton(.forward(15), tip: "Forward 15 seconds")
  let muteButton = ISABarButton(.volume, tip: "Mute", key: "M")
  let items: [ISABarItem: ISABarButton]
  let elapsedLabel = NSTextField(labelWithString: "0:00")
  let remainingLabel = NSTextField(labelWithString: "0:00")
  let titleLabel = NSTextField(labelWithString: "")
  private let subtitleLabel = NSTextField(labelWithString: "")
  private let endsLabel = NSTextField(labelWithString: "")
  /// Title, badges and "Ends at": fades while the seek bar's picture is shown over it.
  private let titleRow = ISABarPassthroughView(frame: .zero)
  private var badgeViews: [(ISABarSurface, NSTextField)] = []
  private let panel = ISABarPanelView(frame: .zero)
  /// Where the bar takes the mouse (draws nothing).
  let zone = ISABarPassthroughView(frame: .zero)
  private let scrim = CAGradientLayer()
  private let volumeBox = ISABarSurface(frame: .zero)
  private let middleCapsule = ISABarSurface(frame: .zero)
  private let endCapsule = ISABarSurface(frame: .zero)
  private var dividers: [ISABarSurface] = []
  private var usedDividers = 0
  let tip = ISABarTip(frame: .zero)
  /// The character theme under the labels, nil without one.
  private(set) var themeView: ISAThemeView?
  private var themeObserver: NSObjectProtocol?
  private var tipWork: DispatchWorkItem?
  /// Set while a menu panel or the assistant is open: no name tags then.
  var tipsAllowed: () -> Bool = { true }

  var allButtons: [ISABarButton] { [playButton, backButton, forwardButton, muteButton] + ISABarItem.allCases.compactMap { items[$0] } }

  init(design: ISABarLayout, style: ISABarStyle) {
    self.design = design
    self.style = style
    var b: [ISABarItem: ISABarButton] = [:]
    b[.audio] = ISABarButton(.audio, tag: Preference.ToolBarButton.audioTrack.rawValue, tip: "Audio", key: "A")
    b[.subtitles] = ISABarButton(.subtitles, tag: Preference.ToolBarButton.subTrack.rawValue, tip: "Subtitles", key: "S")
    b[.speed] = ISABarButton(.speed, tip: "Playback speed")
    b[.isa] = ISABarButton(.isa, tip: "Ask \(ISAAssistant.displayName)")
    b[.fill] = ISABarButton(.fillArrows(on: false), tag: Preference.ToolBarButton.blackBars.rawValue, tip: "Fill screen · scroll to zoom", key: "B")
    b[.fullScreen] = ISABarButton(.fullScreen, tag: Preference.ToolBarButton.fullScreen.rawValue, tip: "Full screen", key: "F")
    b[.pip] = ISABarButton(.pip, tip: "Mini player")
    b[.next] = ISABarButton(.next, tip: "Next")
    b[.settings] = ISABarButton(.settings, tag: Preference.ToolBarButton.settings.rawValue, tip: "Quick settings")
    b[.scenes] = ISABarButton(.scene(on: false), tip: "Start a favorite scene")
    items = b
    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    scrim.startPoint = CGPoint(x: 0.5, y: 0)
    scrim.endPoint = CGPoint(x: 0.5, y: 1)
    scrim.locations = [0, 0.4, 1]
    scrim.actions = ["bounds": NSNull(), "position": NSNull(), "colors": NSNull(), "hidden": NSNull()]
    layer?.addSublayer(scrim)
    for v in [zone, panel, volumeBox, middleCapsule, endCapsule, titleRow] as [NSView] { addSubview(v) }
    for l in [subtitleLabel, titleLabel, endsLabel] {
      l.textColor = .white
      l.lineBreakMode = .byTruncatingTail
      titleRow.addSubview(l)
    }
    for l in [elapsedLabel, remainingLabel] { l.lineBreakMode = .byClipping; addSubview(l) }
    remainingLabel.alignment = .right
    endsLabel.alignment = .right
    volumeSlider.growsOnHover = false
    addSubview(seekBar)
    addSubview(volumeSlider)
    allButtons.forEach { b in
      addSubview(b)
      b.onHover = { [weak self] button, inside in self?.hovered(button, inside) }
    }
    addSubview(tip)
    themeObserver = NotificationCenter.default.addObserver(forName: .isaThemeChanged, object: nil, queue: .main) { [weak self] _ in self?.updateTheme() }
    updateTheme()
  }

  deinit { if let themeObserver { NotificationCenter.default.removeObserver(themeObserver) } }

  required init?(coder: NSCoder) { fatalError() }

  override var mouseDownCanMoveWindow: Bool { false }

  func set(design: ISABarLayout, style: ISABarStyle) {
    guard design != self.design || style != self.style else { return }
    self.design = design
    self.style = style
    tip.hide()
    apply(state)
    needsLayout = true
  }

  // MARK: State

  func show(_ new: State) {
    guard new != state else { return }
    let old = state
    apply(new)
    // Widths that depend on a text.
    if old.title != new.title || old.subtitle != new.subtitle || old.badges != new.badges || old.endsAt != new.endsAt
        || old.audioName != new.audioName || old.subtitleName != new.subtitleName || old.speed != new.speed
        || old.elapsed.count != new.elapsed.count || old.remaining.count != new.remaining.count { needsLayout = true }
  }

  private func apply(_ n: State) {
    state = n
    if !seekBar.isDragging { seekBar.value = n.position }
    seekBar.secondary = n.buffered
    seekBar.marks = n.chapters
    seekBar.scenes = n.scenes
    seekBar.openScene = n.openScene
    if elapsedLabel.stringValue != n.elapsed { elapsedLabel.stringValue = n.elapsed }
    if remainingLabel.stringValue != n.remaining { remainingLabel.stringValue = n.remaining }
    playButton.glyph = n.paused ? .play : .pause
    playButton.tip = n.paused ? "Play" : "Pause"
    backButton.glyph = .back(n.skip)
    forwardButton.glyph = .forward(n.skip)
    backButton.tip = "Back \(n.skip) seconds"
    forwardButton.tip = "Forward \(n.skip) seconds"
    muteButton.glyph = n.muted ? .muted : n.volume < 0.34 ? .volumeLow : .volume
    muteButton.tip = n.muted ? "Sound on" : "Mute"
    muteButton.isEnabled = n.hasAudio
    if !volumeSlider.isDragging { volumeSlider.value = n.volume }

    func b(_ i: ISABarItem) -> ISABarButton { items[i]! }
    b(.audio).label = "Audio"
    b(.audio).value = n.audioName
    b(.subtitles).label = "Subtitles"
    b(.subtitles).value = n.subtitleName
    b(.subtitles).glyph = n.subtitlesOn && !valueShown(.subtitles) ? .subtitlesOn : .subtitles
    let speedLook = look(of: .speed)
    b(.speed).text = speedLook == .icon ? n.speed : nil
    b(.speed).label = speedLook == .labelled ? "\(n.speed) Speed" : "Speed"
    b(.speed).value = n.speed
    b(.isa).label = look(of: .isa) == .labelled ? "\(ISAAssistant.displayName) AI" : "Ask \(ISAAssistant.displayName)"
    b(.fill).glyph = design.hasTitleRow ? .fillPicture(on: n.filled) : .fillArrows(on: n.filled)
    b(.fill).text = boxed(.fill) ? nil : n.zoom
    b(.fill).value = n.zoom
    b(.fill).label = "Fill screen"
    b(.fill).isOn = n.filled || n.zoom != nil
    b(.fullScreen).glyph = n.fullScreen ? .exitFullScreen : .fullScreen
    b(.fullScreen).label = n.fullScreen ? "Exit" : "Full screen"
    b(.fullScreen).tip = n.fullScreen ? "Leave full screen" : "Full screen"
    b(.pip).label = "Mini player"
    b(.pip).isOn = n.pip
    b(.next).label = "Next"
    b(.next).isEnabled = n.hasNext
    b(.settings).label = "Settings"
    b(.scenes).glyph = .scene(on: n.marking)
    b(.scenes).label = "Scenes"
    b(.scenes).tip = (n.marking ? "End the scene and save it" : "Start a favorite scene") + " · right-click for the list"
    b(.scenes).isOn = n.marking
    titleLabel.stringValue = n.title
    subtitleLabel.stringValue = n.subtitle
    endsLabel.stringValue = n.endsAt
  }

  private func zone(of item: ISABarItem) -> Int { style.zones.firstIndex { $0.contains(item) } ?? 0 }

  /// How a button looks where it sits in this layout.
  private func look(of item: ISABarItem) -> ISABarButton.Look {
    switch design {
    case .pill: return .icon
    case .panel: return style.labels ? .labelled : .icon
    case .info:
      switch zone(of: item) {
      case 0: return .icon
      case 1: return [.isa, .audio, .subtitles, .speed].contains(item) ? .chip(accented: item == .isa) : .icon
      default: return .chip(accented: item == .isa)
      }
    case .capsules: return zone(of: item) == 1 ? .segment : .icon
    }
  }

  private func boxed(_ item: ISABarItem) -> Bool {
    switch look(of: item) {
    case .chip, .segment: true
    default: false
    }
  }
  private func valueShown(_ item: ISABarItem) -> Bool { boxed(item) }

  // MARK: Name tags

  private func hovered(_ button: ISABarButton, _ inside: Bool) {
    tipWork?.cancel()
    guard inside, tipsAllowed() else { tip.hide(); return }
    let work = DispatchWorkItem { [weak self, weak button] in
      guard let self, let button, self.tipsAllowed(), !button.isHidden else { return }
      self.showTip(for: button)
    }
    tipWork = work
    // Moving on to the next button shows its tag at once.
    DispatchQueue.main.asyncAfter(deadline: .now() + (tip.isHidden ? 0.35 : 0.02), execute: work)
  }

  func showTip(for button: ISABarButton) {
    let f = button.coreFrame
    tip.show(button.tip, key: button.tipKey, centre: f.midX, bottom: f.maxY + 8 * s, limit: (8 * s)...(bounds.width - 8 * s), scale: max(0.85, s),
             palette: palette)
  }

  func hideTip() { tipWork?.cancel(); tip.hide() }

  /// Make room for the picture over the seek bar.
  func fadeTitleRow(_ out: Bool) {
    let target: CGFloat = out ? 0 : 1
    guard design.hasTitleRow, titleRow.alphaValue != target || titleFading != out else { return }
    titleFading = out
    NSAnimationContext.runAnimationGroup { $0.duration = 0.14; titleRow.animator().alphaValue = target }
  }
  private var titleFading = false

  // MARK: Sizes

  /// Scale of everything: 1 in a window 1440 points wide, times the size chosen in Settings.
  static func scale(forWidth width: CGFloat, style: ISABarStyle) -> CGFloat {
    min(2.2, max(0.62, width / 1440)) * CGFloat(style.size)
  }
  private var s: CGFloat { fixedScale.map { $0 * CGFloat(style.size) } ?? ISABarFace.scale(forWidth: bounds.width, style: style) }
  /// Edges of boxes and capsules; finer in the small pictures in Settings.
  private var hairline: CGFloat { s < 0.5 ? 0.5 : 1 }
  private var palette: ISABarPalette { ISATheme.palette ?? style.palette(for: design) }

  /// Rows of the design, from the bottom edge up, before scaling.
  private struct Rows {
    var controls: CGFloat      // centre of the buttons
    var seek: CGFloat          // centre of the seek bar
    var title: CGFloat = 0     // centre of the film's name
    var panel: ClosedRange<CGFloat>?
    var top: CGFloat           // height of the whole bar
  }

  private static func rows(_ design: ISABarLayout, _ style: ISABarStyle, compact: Bool) -> Rows {
    let b = CGFloat(style.buttonSize), p = CGFloat(style.playSize), gap = CGFloat(style.bottomGap)
    switch design {
    case .pill:
      let h = max(96, 68 * b * p + 28, 60 * b + 28), y = 30 * gap
      return Rows(controls: y + h / 2, seek: y + h + 52, panel: y...(y + h), top: y + h + 52 + 18)
    case .panel:
      // The seek bar sits in the middle between the panel's top edge and the top of the buttons' icons.
      let row = max(60 * b, 72 * b * p - 12), h = 146 - 60 + row, y = 32 * gap
      return Rows(controls: y + 16.5 + row / 2, seek: y + h - 35.5, panel: y...(y + h), top: y + h)
    case .info, .capsules:
      let play: CGFloat = design == .info ? 64 : 58
      let row = max(play * b * p, 50 * b), y = (design == .info ? 20 : 22) * gap
      let controls = y + row / 2, seek = y + row + 12 + 11
      let hasTitle = !compact && (style.title || style.badges || style.endsAt || !style.visible(0).isEmpty && design == .info)
      let title = seek + 11 + 12 + 17
      return Rows(controls: controls, seek: seek, title: hasTitle ? title : 0,
                  top: !hasTitle ? seek + 16 : title + (style.title ? 41 : 20))
    }
  }

  private static func compact(width: CGFloat) -> Bool { width < 560 }

  static func height(forWidth width: CGFloat, design: ISABarLayout, style: ISABarStyle) -> CGFloat {
    ceil(rows(design, style, compact: compact(width: width)).top * scale(forWidth: width, style: style))
  }

  static func height(scale: CGFloat, design: ISABarLayout, style: ISABarStyle) -> CGFloat {
    ceil(rows(design, style, compact: false).top * scale * CGFloat(style.size))
  }

  /// Top of the seek bar's row: panels and the preview picture open above it.
  var seekTop: CGFloat { seekBar.bandFrame.maxY }
  /// Subtitles stay above this while the bar shows: its top (or the film's name) plus a clear gap.
  var subtitleFloor: CGFloat { panelFloor + 40 * s }
  /// Menu panels open above this: the film's name stays readable.
  var panelFloor: CGFloat { layoutSubtreeIfNeeded(); return titleRow.isHidden ? max(seekTop, panel.isHidden ? 0 : panel.frame.maxY) : bounds.height }

  /// The same for a panel between these x positions: right above the seek bar, unless it would cover
  /// something in the film's title line there (name, badges, small buttons). "Ends at" makes way instead.
  func panelFloor(over x: ClosedRange<CGFloat>) -> CGFloat {
    layoutSubtreeIfNeeded()
    let low = max(seekTop, panel.isHidden ? 0 : panel.frame.maxY)
    guard !titleRow.isHidden else { return low }
    var taken: [NSRect] = titleLabel.isHidden ? [] : [titleLabel.frame]
    if !subtitleLabel.isHidden {
      var r = subtitleLabel.frame   // the label runs across the bar, its text doesn't
      r.size.width = min(r.width, width(of: subtitleLabel))
      taken.append(r)
    }
    taken += badgeViews.filter { !$0.0.isHidden }.map(\.0.frame)
    taken += items.values.filter { !$0.isHidden && $0.frame.minY > seekTop - 4 * s }.map(\.coreFrame)
    let gap = 12 * s
    return taken.filter { $0.maxX + gap > x.lowerBound && $0.minX - gap < x.upperBound }.map(\.maxY).reduce(low, max)
  }

  /// Where an open panel covers the bar, nil without one: "Ends at" fades out under it.
  func panelCovers(_ x: ClosedRange<CGFloat>?) {
    let under = x.map { endsLabel.frame.maxX + 12 * s > $0.lowerBound && endsLabel.frame.minX - 12 * s < $0.upperBound } ?? false
    NSAnimationContext.runAnimationGroup { $0.duration = 0.14; endsLabel.animator().alphaValue = under ? 0 : 1 }
  }

  // MARK: Layout

  private func snap(_ v: CGFloat) -> CGFloat {
    let k = window?.backingScaleFactor ?? 2
    return (v * k).rounded() / k
  }

  private func place(_ b: ISABarButton, centreX x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, bleed: CGFloat = 0) {
    placed.insert(ObjectIdentifier(b))
    b.bleed = bleed
    b.frame = NSRect(x: snap(x - width / 2) - bleed, y: snap(y - height / 2) - bleed, width: snap(width) + 2 * bleed, height: snap(height) + 2 * bleed)
  }

  /// Buttons given a place in this pass; the others are hidden at its end. (Hiding them all first
  /// would end the highlight and name tag of the one under the mouse.)
  private var placed: Set<ObjectIdentifier> = []

  private func divider(x: CGFloat, y: CGFloat, height: CGFloat, color: NSColor) {
    if usedDividers == dividers.count {
      let d = ISABarSurface(frame: .zero)
      addSubview(d, positioned: .below, relativeTo: seekBar)
      dividers.append(d)
    }
    let d = dividers[usedDividers]
    usedDividers += 1
    d.isHidden = false
    d.frame = NSRect(x: snap(x), y: snap(y - height / 2), width: 1, height: snap(height))
    d.set(fill: color, radius: 0)
  }

  override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); needsLayout = true }
  override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); needsLayout = true }

  override func layout() {
    super.layout()
    guard bounds.width > 10 else { return }
    usedDividers = 0
    [volumeBox, middleCapsule, endCapsule].forEach { $0.isHidden = true }
    placed = []
    let compact = fixedScale == nil && ISABarFace.compact(width: bounds.width)
    let r = ISABarFace.rows(design, style, compact: compact)
    skinButtons()
    // The labelled panel has everything on it; the other layouts need the fade to stay readable on a bright film.
    scrim.isHidden = design == .panel
    panel.isHidden = design.hasTitleRow
    titleRow.isHidden = !design.hasTitleRow || r.title == 0
    if !scrim.isHidden { layoutScrim() }
    switch design {
    case .pill: layoutPill(r)
    case .panel: layoutPanel(r)
    case .info: layoutInfo(r)
    case .capsules: layoutCapsules(r)
    }
    for (item, b) in items {
      let l = style.look(for: item)
      b.iconSize *= CGFloat(l.iconSize)
      b.fontSize *= CGFloat(l.textSize)
    }
    for b in [backButton, forwardButton, muteButton] { b.iconSize *= CGFloat(style.buttonLook.iconSize) }
    for b in allButtons { b.isHidden = !placed.contains(ObjectIdentifier(b)) }
    for d in dividers.dropFirst(usedDividers) { d.isHidden = true }
    let top = seekBar.bandFrame.maxY + 6 * s
    zone.frame = design.hasTitleRow ? NSRect(x: 0, y: 0, width: bounds.width, height: top)
      : panel.frame.union(NSRect(x: elapsedLabel.frame.minX, y: panel.frame.minY, width: remainingLabel.frame.maxX - elapsedLabel.frame.minX,
                                 height: max(panel.frame.height, (design == .pill ? top : panel.frame.maxY) - panel.frame.minY)))
    for b in allButtons where !b.isHidden { b.updateTrackingAreas() }
    evenNames()
    layoutTheme()
  }

  /// Boxes of one group show their names all or not at all, in one text size.
  private func evenNames() {
    let group = items.values.filter { !$0.isHidden && $0.value != nil && $0.look != .icon && $0.look != .labelled }
    let fits = group.map(\.rowFit)
    let all = !fits.contains(nil)
    let scale = fits.compactMap { $0 }.min() ?? 1
    group.forEach { $0.showsName = all; $0.rowScale = all ? scale : 1 }
  }

  private func layoutScrim() {
    let k = CGFloat(style.background)
    let base = style.themeValue == .tinted ? ISABarPalette.mix(palette.deep, .black, 0.9) : NSColor.black
    scrim.frame = NSRect(x: 0, y: 0, width: bounds.width, height: (design == .pill ? 290 : 340) * s)
    scrim.colors = (design == .pill ? [0.6, 0.5, 0] : [0.9, 0.675, 0]).map { base.withAlphaComponent(min(1, $0 * k)).cgColor }
  }

  /// Colours, text sizes and glow for the current design.
  private func skinButtons() {
    let p = palette, theme = style.themeValue, glow = CGFloat(style.glow), k = CGFloat(style.background)
    let overFilm = design.hasTitleRow
    let (fill, edge) = theme.surface(p, capsule: design == .capsules)
    var plain = ISABarButton.Skin()
    plain.palette = p
    plain.fill = fill.withAlphaComponent(min(1, fill.alphaComponent * k))
    plain.edge = edge
    plain.radial = !overFilm
    plain.line = hairline
    // On the film itself icons are always white; on a panel, box or capsule they follow the theme.
    var onSurface = plain
    onSurface.ink = theme.ink
    onSurface.softInk = theme.softInk(panel: !overFilm)
    let lit = litColours(p)
    for (item, b) in items {
      b.look = look(of: item)
      let surface = !overFilm || b.look == .segment || (design == .capsules && zone(of: item) == 2)
        || { if case .chip(let accented) = b.look { return !accented || theme == .light }; return false }()
      var skin = surface ? onSurface : plain
      (skin.lit, skin.litInk) = lit
      b.skin = dressed(skin, style.look(for: item), b.look, p)
    }
    // Skips and mute follow the icons of all buttons, without a background.
    var icons = style.buttonLook
    (icons.fill, icons.opacity, icons.outline) = ("auto", nil, nil)
    for b in [backButton, forwardButton] { b.look = .icon; b.skin = dressed(overFilm ? plain : onSurface, icons, .icon, p) }
    muteButton.look = .icon
    muteButton.skin = dressed(overFilm && design != .capsules ? plain : onSurface, icons, .icon, p)
    var play = plain
    let (radius, alpha): (CGFloat, CGFloat) = switch design {
    case .pill: (12, 0.45)
    case .panel: (6, 0.35)
    case .info: (20, 0.55)
    case .capsules: (20, 0.6)
    }
    play.glowRadius = radius * s * (0.6 + 0.4 * glow)
    play.glowAlpha = glow < 0.02 ? 0 : min(1, alpha * glow)
    playButton.look = .play
    playButton.skin = play

    var seek = ISABarSlider.Skin()
    seek.palette = p
    let motion = style.movingLight && allowsMotion
    seek.moving = motion
    // The slim pill's seek bar floats on the film; the labelled panel's sits on the panel.
    seek.ink = design == .panel ? theme.ink : .white
    let thick = CGFloat(style.seekThickness)
    let height: CGFloat = switch design { case .pill, .capsules: 6; case .panel: 7; case .info: 5 }
    seek.trackAlpha = overFilm ? 0.26 : 0.20
    seek.bufferedAlpha = overFilm ? 0.34 : 0.22
    seek.knob = (overFilm ? 16 : 18) * s * max(0.8, min(1.4, 0.5 + 0.5 * thick))
    seek.ringWidth = (overFilm ? 5 : 3) * s * min(1, glow)
    seek.glowAlpha = min(1, (overFilm ? 0.65 : design == .pill ? 0.55 : 0.45) * glow)
    seek.glowRadius = (overFilm ? 6 : design == .pill ? 3.5 : 2) * s * (0.6 + 0.4 * glow)
    seek.chapterGap = style.chapters ? 4 * s : 0
    seekBar.trackHeight = max(2, height * s * thick)
    seekBar.skin = seek
    // Everything about the marks is in units of the knob beside them.
    let art = ISATheme.current.map { ISASceneArt($0) } ?? ISASceneArt(p, onLight: design == .panel && theme == .light)
    let unit = art.kind == .plain ? seek.knob / 18 : themeUnit
    seekBar.sceneLook = .init(art: art, unit: unit, knob: art.knob * unit)

    var vol = seek
    vol.moving = false
    vol.chapterGap = 0
    vol.ink = !overFilm || design == .capsules ? theme.ink : .white
    vol.trackAlpha = overFilm ? 0.28 : 0.20
    vol.knob = 12 * s
    vol.ringWidth = overFilm ? 0 : 2 * s * min(1, glow)
    vol.glowAlpha = overFilm ? 0 : seek.glowAlpha
    vol.glowRadius = overFilm ? 0 : seek.glowRadius * 0.8
    volumeSlider.trackHeight = max(2, (design == .pill ? 6 : design == .panel ? 5 : 4) * s)
    volumeSlider.skin = vol
  }

  /// Buttons that are on: the colours of the play button, or the chosen one.
  private func litColours(_ p: ISABarPalette) -> ([NSColor]?, NSColor) {
    if style.litColor == "white" { return (nil, .white) }
    guard let c = ISABarPalette.hex(style.litColor) else { return ([p.light, p.mid, p.deep], p.onAccent) }
    return ([c, c], ISABarPalette.luminance(c) > 0.68 ? ISABarPalette.hex(0x10131A) : .white)
  }

  /// `base` with the look chosen in Settings.
  private func dressed(_ base: ISABarButton.Skin, _ l: ISABarButtonLook, _ kind: ISABarButton.Look, _ p: ISABarPalette) -> ISABarButton.Skin {
    var k = base
    let accentEdge = ISABarPalette.mix(p.light, p.mid, 0.35).withAlphaComponent(0.45)
    let isChip: Bool, accented: Bool
    if case .chip(let a) = kind { isChip = true; accented = a } else { isChip = false; accented = false }
    k.boxed = isChip || l.fill != "auto" || l.opacity != nil || l.outline != nil
    switch l.fill {
    case "auto":
      if accented { k.tint = 0.16; k.edge = accentEdge }
      else if !isChip, l.opacity == nil { k.fill = .clear }
    case "clear": break
    case "accent": k.tint = 0.4; k.edge = accentEdge
    case "none": k.fill = .clear; k.edge = .clear
    default: if let c = ISABarPalette.hex(l.fill) { k.fill = c.withAlphaComponent(0.4) }
    }
    if let o = l.opacity, l.fill != "none" {
      if k.tint != nil { k.tint = CGFloat(o) } else { k.fill = k.fill.withAlphaComponent(CGFloat(o)) }
    }
    if let o = l.outline {
      let c = k.tint != nil ? accentEdge : l.fill == "none" ? base.edge : k.edge
      k.edge = c.withAlphaComponent(CGFloat(o))
    }
    func colour(_ s: String) -> NSColor? { s == "accent" ? ISABarPalette.mix(p.light, p.mid, 0.35) : ISABarPalette.hex(s) }
    k.icon = colour(l.icon) ?? k.ink
    if let c = colour(l.text) { k.ink = c; k.softInk = c.withAlphaComponent(0.8) }
    k.fontDesign = l.fontDesign
    k.fontWeight = l.fontWeight
    k.iconLine = CGFloat(l.iconLine)
    return k
  }

  private func layoutSeek(x0: CGFloat, x1: CGFloat, y: CGFloat) {
    let font = NSFont.monospacedDigitSystemFont(ofSize: 15 * s, weight: .medium)
    let h = ceil(font.ascender - font.descender) + 2
    for l in [elapsedLabel, remainingLabel] { l.font = font }
    let onLight = design == .panel && style.themeValue == .light
    elapsedLabel.textColor = onLight ? style.themeValue.ink : .white
    remainingLabel.textColor = onLight ? style.themeValue.ink : design.hasTitleRow ? .white : ISABarPalette.hex(0xCFE0F5)
    func width(_ l: NSTextField) -> CGFloat {
      // Digits have one width, so the bar only moves when a digit is added.
      ceil((l.stringValue as NSString).size(withAttributes: [.font: font]).width) + 1
    }
    let wl = width(elapsedLabel), wr = width(remainingLabel), pad: CGFloat = 2   // the labels' own inset
    let ly = snap(y - h / 2 - 0.5 * s)
    elapsedLabel.frame = NSRect(x: snap(x0) - pad, y: ly, width: wl + 2 * pad, height: h)
    remainingLabel.frame = NSRect(x: snap(x1) - wr - pad, y: ly, width: wr + 2 * pad, height: h)
    let gap = 16 * s, row = 24 * s
    let bar = NSRect(x: snap(x0 + wl + gap), y: snap(y - row / 2), width: max(8, snap(x1 - wr - gap) - snap(x0 + wl + gap)), height: snap(row))
    seekBar.bleed = round(16 * s)
    seekBar.frame = bar.insetBy(dx: -seekBar.bleed, dy: -seekBar.bleed)
  }

  private func layoutVolume(x0: CGFloat, x1: CGFloat, y: CGFloat) {
    guard style.volumeSlider, x1 - x0 > 24 * min(1, s) else { volumeSlider.isHidden = true; return }
    volumeSlider.isHidden = false
    volumeSlider.bleed = round(12 * s)
    volumeSlider.frame = NSRect(x: snap(x0), y: snap(y - 12 * s), width: snap(x1 - x0), height: snap(24 * s))
      .insetBy(dx: -volumeSlider.bleed, dy: -volumeSlider.bleed)
  }

  /// Back, play, forward around `x`.
  private func layoutTransport(x: CGFloat, y: CGFloat, skip: CGFloat, icon: CGFloat, play: CGFloat, playIcon: CGFloat, gap: CGFloat) {
    let b = CGFloat(style.buttonSize) * s, p = play * b * CGFloat(style.playSize)
    for k in [backButton, forwardButton] { k.iconSize = icon * b }
    playButton.iconSize = playIcon * b * CGFloat(style.playSize)
    place(playButton, centreX: x, y: y, width: p, height: p, bleed: ceil(playButton.skin.glowRadius * 1.5) + 2)
    let d = p / 2 + gap * s + skip * b / 2
    place(backButton, centreX: x - d, y: y, width: skip * b, height: skip * b)
    place(forwardButton, centreX: x + d, y: y, width: skip * b, height: skip * b)
  }

  /// Leave out the least important buttons until `needed` fits into `room`.
  private func fit(_ list: [ISABarItem], room: CGFloat, needed: ([ISABarItem]) -> CGFloat) -> [ISABarItem] {
    var kept = list
    for item in ISABarItem.dropOrder where needed(kept) > room + 0.5 { kept.removeAll { $0 == item } }
    return kept
  }

  // MARK: Slim pill

  private func layoutPill(_ r: Rows) {
    let b = CGFloat(style.buttonSize), w = min(1040 * s * CGFloat(style.barWidth) * max(1, b), bounds.width - 24 * min(1, s))
    let frame = NSRect(x: snap((bounds.width - w) / 2), y: snap(r.panel!.lowerBound * s), width: snap(w),
                       height: snap((r.panel!.upperBound - r.panel!.lowerBound) * s))
    layoutFloating(frame, radius: 48, ring: 0.42, halo: 0.16)
    let y = frame.midY
    let seekWidth = min(1280 * s * CGFloat(style.barWidth), bounds.width - 32 * min(1, s))
    layoutSeek(x0: (bounds.width - seekWidth) / 2, x1: (bounds.width + seekWidth) / 2, y: r.seek * s)
    layoutTransport(x: bounds.width / 2, y: y, skip: 58, icon: 32, play: 68, playIcon: 32, gap: 20)
    let pad = 26 * s, inner = 30 * s, size = 60 * b * s
    let leftEdge = frame.minX + pad, leftEnd = backButton.coreFrame.minX - inner
    let rightStart = forwardButton.coreFrame.maxX + inner, rightEdge = frame.maxX - pad
    items.values.forEach { $0.iconSize = 32 * b * s; $0.fontSize = 18 * b * s }
    muteButton.iconSize = 32 * b * s

    // Left: volume first, then the buttons, spread evenly up to the centre group.
    let mute = 48 * b * s
    let slider = style.volumeSlider ? 124 * s * CGFloat(style.volumeLength) : 0
    var sliderWidth = slider
    let wanted = style.visible(0)
    let roomLeft = leftEnd - leftEdge
    func needLeft(_ l: [ISABarItem]) -> CGFloat { mute + (sliderWidth > 0 ? sliderWidth + 22 * s : 0) + CGFloat(l.count) * size }
    if needLeft(wanted) > roomLeft { sliderWidth = max(0, min(slider, roomLeft - mute - 22 * s - CGFloat(wanted.count) * size)) }
    if sliderWidth < 40 * s { sliderWidth = 0 }
    let left = fit(wanted, room: roomLeft, needed: needLeft)
    place(muteButton, centreX: leftEdge + mute / 2, y: y, width: mute, height: mute)
    let sliderX = leftEdge + mute + 2 * s
    if sliderWidth > 0 { layoutVolume(x0: sliderX, x1: sliderX + sliderWidth, y: y) } else { volumeSlider.isHidden = true }
    let volumeEnd = sliderWidth > 0 ? sliderX + sliderWidth : leftEdge + mute
    if !left.isEmpty {
      let gap = (leftEnd - volumeEnd - CGFloat(left.count) * size) / CGFloat(left.count)
      for (i, item) in left.enumerated() {
        place(items[item]!, centreX: volumeEnd + gap + (size + gap) * CGFloat(i) + size / 2, y: y, width: size, height: size)
      }
    }
    spread(style.visible(1), from: rightStart, to: rightEdge, y: y, width: { _ in size }, height: size)
  }

  /// Buttons spread evenly: the first starts at `x0`, the last ends at `x1`.
  private func spread(_ wanted: [ISABarItem], from x0: CGFloat, to x1: CGFloat, y: CGFloat, width: (ISABarItem) -> CGFloat, height: CGFloat) {
    let list = fit(wanted, room: x1 - x0) { $0.reduce(0) { $0 + width($1) } }
    guard !list.isEmpty else { return }
    let total = list.reduce(0) { $0 + width($1) }
    let gap = list.count > 1 ? (x1 - x0 - total) / CGFloat(list.count - 1) : 0
    var x = list.count > 1 ? x0 : x1 - total
    for item in list {
      let w = width(item)
      place(items[item]!, centreX: x + w / 2, y: y, width: w, height: height)
      x += w + gap
    }
  }

  private func layoutFloating(_ frame: NSRect, radius: CGFloat, ring: CGFloat, halo: CGFloat) {
    panel.frame = frame
    let glow = CGFloat(style.glow)
    panel.set(theme: style.themeValue, palette: palette, background: CGFloat(style.background),
              radius: max(4, radius * s * CGFloat(style.roundness)), scale: s, ringAlpha: ring * min(1.6, glow),
              haloAlpha: halo * glow, moving: style.movingLight && allowsMotion)
  }

  // MARK: Labelled panel

  private func layoutPanel(_ r: Rows) {
    let b = CGFloat(style.buttonSize), w = min(1200 * s * CGFloat(style.barWidth) * max(1, b), bounds.width - 24 * min(1, s))
    let frame = NSRect(x: snap((bounds.width - w) / 2), y: snap(r.panel!.lowerBound * s), width: snap(w),
                       height: snap((r.panel!.upperBound - r.panel!.lowerBound) * s))
    layoutFloating(frame, radius: 32, ring: 0.3, halo: 0.07)
    let edge = min(28 * s, frame.width * 0.04)
    layoutSeek(x0: frame.minX + edge, x1: frame.maxX - edge, y: r.seek * s)
    let y = r.controls * s
    layoutTransport(x: bounds.width / 2, y: y, skip: 54, icon: 30, play: 72, playIcon: 32, gap: 20)
    let leftEdge = frame.minX + edge, leftEnd = backButton.coreFrame.minX - 34 * s
    let rightStart = forwardButton.coreFrame.maxX + 34 * s, rightEdge = frame.maxX - edge
    let height = 60 * b * s
    items.values.forEach { $0.iconSize = 26 * b * s; $0.fontSize = (style.labels ? 11.5 : 17) * b * s; $0.cornerRadius = 14 * s * CGFloat(style.roundness) }
    muteButton.iconSize = 26 * b * s

    // Left: the volume box takes what the buttons leave.
    let base: [ISABarItem: CGFloat] = [.subtitles: 76, .audio: 68, .speed: style.labels ? 72 : 68]
    func width(_ i: ISABarItem) -> CGFloat { (style.labels ? base[i] ?? 84 : 64) * b * s }
    let mute = 44 * b * s, gap = 15 * s
    let least = style.volumeSlider ? mute + 80 * s : mute
    let room = leftEnd - leftEdge
    func need(_ l: [ISABarItem]) -> CGFloat { l.reduce(0) { $0 + width($1) + gap } + mute }
    let left = fit(style.visible(0), room: room, needed: need)
    let buttons = left.reduce(0) { $0 + width($1) + gap }
    let boxWidth = room - buttons
    let hasSlider = boxWidth >= least && style.volumeSlider
    volumeBox.isHidden = !hasSlider
    if hasSlider {
      volumeBox.frame = NSRect(x: snap(leftEdge), y: snap(y - height / 2), width: snap(boxWidth), height: snap(height))
      volumeBox.set(fill: style.themeValue.ink.withAlphaComponent(0.05), radius: 14 * s * CGFloat(style.roundness))
      place(muteButton, centreX: leftEdge + 8 * s + mute / 2, y: y, width: mute, height: mute)
      let x0 = leftEdge + 8 * s + mute + 10 * s
      layoutVolume(x0: x0, x1: x0 + (leftEdge + boxWidth - 16 * s - x0) * min(1, CGFloat(style.volumeLength)), y: y)
    } else {
      volumeSlider.isHidden = true
      place(muteButton, centreX: leftEdge + mute / 2, y: y, width: mute, height: mute)
    }
    if hasSlider {
      var x = leftEdge + boxWidth
      for item in left {
        place(items[item]!, centreX: x + gap + width(item) / 2, y: y, width: width(item), height: height)
        x += gap + width(item)
      }
    } else if !left.isEmpty {
      // No slider: spread the buttons evenly up to the centre group.
      let free = (leftEnd - leftEdge - mute - left.reduce(0) { $0 + width($1) }) / CGFloat(left.count)
      var x = leftEdge + mute
      for item in left {
        place(items[item]!, centreX: x + free + width(item) / 2, y: y, width: width(item), height: height)
        x += free + width(item)
      }
    }
    let right = style.visible(1)
    // 96 wide each in the design; narrower when more buttons are shown.
    let share = right.isEmpty ? 0 : (rightEdge - rightStart) / CGFloat(right.count)
    let rw = min(96 * b * s, max(share - 2 * s, (style.labels ? 78 : 62) * b * s))
    spread(right, from: rightStart, to: rightEdge, y: y, width: { _ in rw }, height: height)
  }

  // MARK: Title row (info bar, grouped capsules)

  /// Room for the whole text (a label draws 2 points inside its frame, and cuts the text when it is a hair too narrow).
  private func width(of l: NSTextField) -> CGFloat {
    ceil((l.stringValue as NSString).size(withAttributes: [.font: l.font!]).width) + 6
  }

  /// `right`: where "Ends at" must end.
  private func layoutTitle(_ r: Rows, edge: CGFloat, right: CGFloat) {
    guard r.title > 0 else { return }
    titleRow.frame = bounds
    let y = r.title * s
    let endsFont = NSFont.systemFont(ofSize: (design == .info ? 15 : 14) * s)
    endsLabel.font = endsFont
    endsLabel.textColor = ISABarPalette.hex(0xD5D8DC)
    endsLabel.isHidden = !style.endsAt || state.endsAt.isEmpty
    var limit = right
    if !endsLabel.isHidden {
      let w = width(of: endsLabel), h = ceil(endsLabel.intrinsicContentSize.height)
      // Level with the name in the info bar; a little lower, near the time left, in the capsules.
      let cy = design == .info ? y : y - 9 * s
      endsLabel.frame = NSRect(x: snap(right - w + 3), y: snap(cy - h / 2), width: w, height: h)
      limit = endsLabel.frame.minX - 24 * s
    }

    let nameFont = NSFont.systemFont(ofSize: 28 * s, weight: .bold)
    titleLabel.font = nameFont
    subtitleLabel.font = .systemFont(ofSize: 14 * s)
    subtitleLabel.textColor = ISABarPalette.hex(0xD5D8DC)
    titleLabel.isHidden = !style.title
    subtitleLabel.isHidden = !style.title || state.subtitle.isEmpty

    // Badges, as many as are known; the name gives way to them.
    let texts = style.badges ? state.badges : []
    while badgeViews.count < texts.count {
      let box = ISABarSurface(frame: .zero), l = NSTextField(labelWithString: "")
      titleRow.addSubview(box)
      titleRow.addSubview(l)
      badgeViews.append((box, l))
    }
    let filled = design == .capsules
    var widths: [CGFloat] = []
    for (i, (box, l)) in badgeViews.enumerated() {
      box.isHidden = i >= texts.count
      l.isHidden = box.isHidden
      guard i < texts.count else { continue }
      l.attributedStringValue = NSAttributedString(string: texts[i], attributes: [
        .font: NSFont.systemFont(ofSize: 12 * s, weight: .bold), .foregroundColor: NSColor.white, .kern: 0.6 * s])
      l.sizeToFit()
      widths.append(round(l.frame.width - 4 + (filled ? 16 : 16) * s))
    }
    let gap = 12 * s
    let badgeTotal = widths.reduce(0) { $0 + $1 + gap }
    var x = edge
    if style.title {
      let natural = width(of: titleLabel)
      let room = max(60 * s, limit - edge - badgeTotal)
      let w = min(natural, room), h = ceil(titleLabel.intrinsicContentSize.height)
      titleLabel.frame = NSRect(x: snap(edge - 2), y: snap(y - h / 2), width: w, height: h)
      let sh = ceil(subtitleLabel.intrinsicContentSize.height)
      subtitleLabel.frame = NSRect(x: snap(edge - 2), y: snap(y + 31.5 * s - sh / 2), width: max(40, limit - edge), height: sh)
      x = edge + w - 5 + gap
    }
    let bh = round(23 * s)
    for i in texts.indices {
      let (box, l) = badgeViews[i]
      if x + widths[i] > limit { box.isHidden = true; l.isHidden = true; continue }
      box.frame = NSRect(x: snap(x), y: snap(y - bh / 2), width: widths[i], height: bh)
      if filled { box.set(fill: NSColor(white: 1, alpha: 0.16), radius: 5 * s) }
      else { box.set(fill: .clear, edge: NSColor(white: 1, alpha: 0.55), radius: 5 * s, line: hairline) }
      l.setFrameOrigin(NSPoint(x: box.frame.midX - l.frame.width / 2 + 0.3 * s, y: snap(box.frame.midY - l.frame.height / 2)))
      x += widths[i] + gap
    }
  }

  // MARK: Info bar

  private func layoutInfo(_ r: Rows) {
    let b = CGFloat(style.buttonSize), bs = b * s
    let edge = max(fixedScale == nil ? 14 : 0, 40 * s), x0 = edge, x1 = bounds.width - edge, y = r.controls * s
    layoutSeek(x0: x0, x1: x1, y: r.seek * s)
    items.values.forEach { $0.fontSize = 16 * bs; $0.iconSize = 23 * bs; $0.cornerRadius = 12 * s * CGFloat(style.roundness) }

    // Title line: "Ends at", a divider, then the small buttons.
    var right = x1
    if r.title > 0 {
      let top = fit(style.visible(0), room: (x1 - x0) * 0.4) { CGFloat($0.count) * 44 * bs }
      if !top.isEmpty {
        for item in top.reversed() {
          let button = items[item]!
          button.iconSize = 24 * bs
          button.fontSize = 14 * bs
          place(button, centreX: right - 20 * bs, y: (r.title + 0.5) * s, width: 40 * bs, height: 40 * bs)
          right -= 44 * bs
        }
        right += 4 * bs
        if style.endsAt, !state.endsAt.isEmpty {
          divider(x: right - 7 * s, y: (r.title) * s, height: 22 * s, color: NSColor(white: 1, alpha: 0.22))
          right -= 21 * s
        }
      }
    }
    layoutTitle(r, edge: x0, right: right)

    layoutTransport(x: bounds.width / 2, y: y, skip: 52, icon: 30, play: 64, playIcon: 32, gap: 24)
    let gap = 24 * s, leftEnd = backButton.coreFrame.minX - gap, rightStart = forwardButton.coreFrame.maxX + gap
    let h = 50 * bs

    // Right: equally wide boxes that fill the side exactly (176 each in the design).
    let between = 10 * s, room = x1 - rightStart
    let boxes = fit(style.visible(2), room: room) { CGFloat($0.count) * 92 * bs + CGFloat(max(0, $0.count - 1)) * between }
    let boxWidth = boxes.isEmpty ? 176 * s : (room - between * CGFloat(boxes.count - 1)) / CGFloat(boxes.count)
    for (i, item) in boxes.enumerated() {
      place(items[item]!, centreX: rightStart + (boxWidth + between) * CGFloat(i) + boxWidth / 2, y: y, width: boxWidth, height: h)
    }

    // Left, from the centre outwards: boxes and icons, a divider, then the volume with the rest.
    muteButton.iconSize = 28 * bs
    let mute = 50 * bs
    let chip = min(boxWidth, 200 * s)
    func width(_ i: ISABarItem) -> CGFloat { if case .chip = look(of: i) { return chip }; return mute }
    let leftRoom = leftEnd - x0
    func need(_ l: [ISABarItem]) -> CGFloat { l.reduce(0) { $0 + width($1) + gap } + mute }
    let left = fit(style.visible(1), room: leftRoom, needed: need)
    var x = leftEnd
    for item in left.reversed() {
      let w = width(item), button = items[item]!
      if button.look == .icon { button.iconSize = 28 * bs }
      place(button, centreX: x - w / 2, y: y, width: w, height: h)
      x -= w + gap
    }
    place(muteButton, centreX: x0 + mute / 2, y: y, width: mute, height: mute)
    let sliderStart = x0 + mute + 12 * s
    if left.isEmpty {
      layoutVolume(x0: sliderStart, x1: sliderStart + min(leftEnd - sliderStart, 260 * s * CGFloat(style.volumeLength)), y: y)
    } else {
      // …slider, 18, divider, 18, first button
      let line = x + gap - 18 * s
      let end = line - 18 * s
      if style.volumeSlider, end - sliderStart > 40 * s {
        layoutVolume(x0: sliderStart, x1: sliderStart + (end - sliderStart) * min(1, CGFloat(style.volumeLength)), y: y)
        divider(x: line, y: y, height: 26 * s, color: NSColor(white: 1, alpha: 0.22))
      } else {
        volumeSlider.isHidden = true
      }
    }
  }

  // MARK: Grouped capsules

  private func layoutCapsules(_ r: Rows) {
    let b = CGFloat(style.buttonSize), bs = b * s
    let edge = max(fixedScale == nil ? 14 : 0, 40 * s), x0 = edge, x1 = bounds.width - edge, y = r.controls * s
    layoutSeek(x0: x0, x1: x1, y: r.seek * s)
    layoutTitle(r, edge: x0, right: x1)
    items.values.forEach { $0.fontSize = 16 * bs; $0.iconSize = 23 * bs; $0.cornerRadius = 25 * s * CGFloat(style.roundness) }
    let (fill, line) = style.themeValue.surface(palette, capsule: true)
    let surface = fill.withAlphaComponent(min(1, fill.alphaComponent * CGFloat(style.background)))
    let radius = 25 * bs * CGFloat(style.roundness), h = 50 * bs

    // Play, back, forward, next…
    let play = 58 * bs * CGFloat(style.playSize), gap = 12 * s, skip = 50 * bs
    playButton.iconSize = 30 * bs * CGFloat(style.playSize)
    backButton.iconSize = 30 * bs
    forwardButton.iconSize = 30 * bs
    place(playButton, centreX: x0 + play / 2, y: y, width: play, height: play, bleed: ceil(playButton.skin.glowRadius * 1.5) + 2)
    var x = x0 + play + gap
    for button in [backButton, forwardButton] { place(button, centreX: x + skip / 2, y: y, width: skip, height: skip); x += skip + gap }

    // Widths of the rest, so that nothing is squeezed: buttons leave one by one in a narrow window.
    func endWidth(_ n: Int) -> CGFloat { n == 0 ? 0 : (20 * s + CGFloat(n) * 72 * bs) }
    let mute = 42 * bs
    var slider = style.volumeSlider ? 170 * s * CGFloat(style.volumeLength) : 0
    func volumeWidth() -> CGFloat { slider > 0 ? 6 * s + mute + 10 * s + slider + 18 * s : mute + 12 * s }
    func need(_ l: [ISABarItem]) -> CGFloat {
      let z = (0..<3).map { k in l.filter { style.zones[k].contains($0) }.count }
      return CGFloat(z[0]) * (skip + gap) + 8 * s + volumeWidth() + (z[1] > 0 ? 28 * s + CGFloat(z[1]) * 120 * bs : 0)
        + (z[2] > 0 ? 12 * s + endWidth(z[2]) : 0)
    }
    let all = (0..<3).flatMap { style.visible($0) }
    let room = x1 - x
    if need(all) > room { slider = max(0, slider - (need(all) - room)); if slider < 50 * s { slider = 0 } }
    let kept = fit(all, room: room, needed: need)
    let zones = (0..<3).map { k in kept.filter { style.zones[k].contains($0) } }

    for item in zones[0] {
      items[item]!.iconSize = 28 * bs
      place(items[item]!, centreX: x + skip / 2, y: y, width: skip, height: skip)
      x += skip + gap
    }
    x += 8 * s
    let vw = volumeWidth()
    volumeBox.isHidden = false
    volumeBox.frame = NSRect(x: snap(x), y: snap(y - h / 2), width: snap(vw), height: snap(h))
    volumeBox.set(fill: surface, edge: line, radius: radius, line: hairline)
    muteButton.iconSize = 25 * bs
    place(muteButton, centreX: x + 6 * s + mute / 2, y: y, width: mute, height: mute)
    if slider > 0 { layoutVolume(x0: x + 6 * s + mute + 10 * s, x1: x + vw - 18 * s, y: y) } else { volumeSlider.isHidden = true }
    x += vw

    // Right capsule at the edge, the middle one fills what is left.
    var right = x1
    if !zones[2].isEmpty {
      let w = endWidth(zones[2].count)
      endCapsule.isHidden = false
      endCapsule.frame = NSRect(x: snap(x1 - w), y: snap(y - h / 2), width: snap(w), height: snap(h))
      endCapsule.set(fill: surface, edge: line, radius: radius, line: hairline)
      let cell = (w - 20 * s) / CGFloat(zones[2].count)
      for (i, item) in zones[2].enumerated() {
        let button = items[item]!
        button.iconSize = 27 * bs
        place(button, centreX: x1 - w + 10 * s + cell * (CGFloat(i) + 0.5), y: y, width: 48 * bs, height: min(48 * bs, h - 2))
      }
      right = x1 - w - 12 * s
    }
    if !zones[1].isEmpty {
      let start = x + 28 * s, w = right - start
      middleCapsule.isHidden = false
      middleCapsule.frame = NSRect(x: snap(start), y: snap(y - h / 2), width: snap(w), height: snap(h))
      middleCapsule.set(fill: surface, edge: line, radius: radius, line: hairline)
      let cell = (w - 12 * s) / CGFloat(zones[1].count)
      for (i, item) in zones[1].enumerated() {
        place(items[item]!, centreX: start + 6 * s + cell * (CGFloat(i) + 0.5), y: y, width: cell, height: h)
        if i > 0 { divider(x: start + 6 * s + cell * CGFloat(i) - 0.5, y: y, height: 24 * s, color: style.themeValue.ink.withAlphaComponent(0.2)) }
      }
    }
  }

  // MARK: Character theme

  func updateTheme() {
    if let o = ISATheme.current {
      if themeView == nil {
        let v = ISAThemeView(o)
        addSubview(v, positioned: .above, relativeTo: zone)
        themeView = v
        v.beforeStep = { [weak self] in self?.feedTheme() }
        v.onStep = { [weak self] in self?.heatLabels() }
        for b in allButtons {
          b.onPressed = { [weak self] in self?.themePressed($0, at: $1) }
          b.onActs = { [weak self] in self?.themeActed($0) }
        }
      }
      themeView?.engine.options = o
      themeView?.engine.still = ISATheme.still
    } else if let v = themeView {
      v.removeFromSuperview()
      themeView = nil
      for b in allButtons { b.theme = nil; b.onPressed = nil; b.onActs = nil }
    }
    let on = themeView != nil
    seekBar.drawnByTheme = on
    volumeSlider.drawnByTheme = on
    for v in [panel, volumeBox, middleCapsule, endCapsule] as [NSView] { v.alphaValue = on ? 0 : 1 }
    tip.hide()
    needsLayout = true
  }

  /// The theme's names for the buttons.
  private func themeKey(_ b: ISABarButton) -> ISAThemeKey? {
    if b === playButton { return .play }
    if b === backButton { return .back }
    if b === forwardButton { return .fwd }
    if b === muteButton { return .vol }
    return items.first { $0.value === b }.map { ISAThemeKey($0.key) }
  }
  func button(_ k: ISAThemeKey) -> ISABarButton? { allButtons.first { themeKey($0) == k } }

  /// What a control is made of in this layout.
  private func themeKind(_ b: ISABarButton) -> Int {
    if b === playButton { return 2 }
    if case .chip = b.look { return 0 }
    guard design.hasTitleRow, b.look == .icon else { return 3 }
    if design == .capsules, b === muteButton || items.contains(where: { $0.value === b && zone(of: $0.key) == 2 }) { return 3 }
    return 1
  }

  /// Which controls this layout shows, in reading order, and how they are built.
  func themeControls() -> [(key: ISAThemeKey, shape: ISATheme.Shape)] {
    layoutSubtreeIfNeeded()
    let shapes: [ISATheme.Shape] = [.plate, .ring, .disc, .cell]
    let shown = allButtons.filter { !$0.isHidden && $0 !== playButton }.sorted { ($0.frame.midX) < ($1.frame.midX) }
    return [(.play, .disc), (.seek, .plate)] + (volumeSlider.isHidden ? [] : [(.volS, .plate)]) + shown.compactMap { b in themeKey(b).map { ($0, shapes[themeKind(b)]) } }
  }

  /// Points per unit of the theme's own drawings: its buttons are 50 high (44 in a pill, 54 on the panel, 52 in capsules).
  private var themeUnit: CGFloat {
    let per: CGFloat
    switch design { case .pill: per = 1.4; case .panel: per = 1.11; case .info: per = 1; case .capsules: per = 0.96 }
    return max(0.05, s * CGFloat(style.buttonSize) * per)
  }

  private func layoutTheme() {
    guard let v = themeView else { return }
    let u = themeUnit
    let boxes: [(NSRect, CGFloat)]
    switch design {
    case .pill: boxes = [(panel.frame, max(4, 48 * s * CGFloat(style.roundness)))]
    case .panel: boxes = [(panel.frame, max(4, 32 * s * CGFloat(style.roundness)))]
    case .info: boxes = []
    case .capsules: boxes = [volumeBox, middleCapsule, endCapsule].filter { !$0.isHidden }.map { ($0.frame, 25 * s * CGFloat(style.buttonSize * style.roundness)) }
    }
    let shown = allButtons.filter { !$0.isHidden }
    let all = boxes.map(\.0) + shown.map(\.coreFrame) + [seekBar.bandFrame] + (volumeSlider.isHidden ? [] : [volumeSlider.bandFrame])
    var area = all.reduce(NSRect.null) { $0.union($1) }
    let o = v.engine.options, side = CGFloat(ISAThemeView.around) * u
    let above = o.character == .gr ? 84 : o.character == .im ? 40 : 40 + 2 * (6 + 24 * o["plume"] + 6 * o["amount"])
    let top = max(area.maxY + 16 * u, seekBar.bandFrame.midY + CGFloat(above) * u), bottom = max(0, area.minY - 30 * u)
    area = NSRect(x: max(0, area.minX - side), y: bottom, width: 0, height: top - bottom)
    area.size.width = min(bounds.width, all.map(\.maxX).max()! + side) - area.minX
    v.set(unit: u)
    v.frame = NSRect(x: snap(area.minX), y: snap(area.minY), width: snap(area.width), height: snap(area.height))
    let k = Double(u), x0 = v.frame.minX, y1 = v.frame.maxY
    func place(_ r: NSRect, _ kind: Int, _ corner: CGFloat = 0, icon: CGFloat? = nil) -> ISAThemePlace {
      ISAThemePlace(kind: kind, x: Double(r.minX - x0) / k, y: Double(y1 - r.maxY) / k, w: Double(r.width) / k, h: Double(r.height) / k,
                    corner: min(Double(corner) / k, Double(r.height) / k / 2), icon: icon.map { Double($0 - x0) / k })
    }
    var places = [ISAThemePlace?](repeating: nil, count: ISAThemeKey.allCases.count)
    for b in shown {
      guard let key = themeKey(b) else { continue }
      let kind = themeKind(b)
      var r = b.coreFrame
      if b.look == .segment { r = r.insetBy(dx: 2, dy: 4 * r.height / 50) }
      places[key.index] = place(r, kind, b.look == .icon ? 12 * u : b.look == .segment ? min(b.cornerRadius, 12 * u) : b.cornerRadius, icon: b.iconX)
      let l = place(b.contentFrame, 0)
      places[key.index]!.label = [l.x, l.y, l.x + l.w, l.y + l.h]
    }
    places[ISAThemeKey.seek.index] = place(seekBar.bandFrame, 4)
    if !volumeSlider.isHidden { places[ISAThemeKey.volS.index] = place(volumeSlider.bandFrame, 5) }
    v.engine.set(places: places, boxes: boxes.map { let p = place($0.0, 0, min($0.1, $0.0.height / 2)); return ISAThemeBox(x: p.x, y: p.y, w: p.w, h: p.h, corner: p.corner) })
    v.ticks = style.chapters ? state.chapters : []
    v.frozen = !allowsMotion
    for l in [elapsedLabel, remainingLabel] { l.textColor = ISABarPalette.hex(o.character == .gr ? 0xECE7E1 : o.character == .im ? 0xF2EEE8 : 0xE1E8E4) }
    feedTheme()
    heatLabels()
    v.refresh()
  }

  private func themePoint(_ p: NSPoint) -> (x: Double, y: Double)? {
    guard let v = themeView else { return nil }
    return (Double((p.x - v.frame.minX) / v.unit), Double((v.frame.maxY - p.y) / v.unit))
  }

  /// What the bar is doing, told to the theme before each picture.
  private func feedTheme() {
    guard let v = themeView else { return }
    let e = v.engine
    v.ticks = style.chapters ? state.chapters : []
    if seekBar.isDragging {
      if !e.draggingSeek { e.beginDrag(seekBar.value) }
      e.set(position: seekBar.value)
    } else {
      e.endDrag()
      e.set(position: seekBar.value)
    }
    e.draggingVolume = volumeSlider.isDragging
    e.set(volume: volumeSlider.value, shown: !volumeSlider.isHidden)
    e.muted = state.muted
    e.playing = !state.paused
    e.filled = state.filled || state.zoom != nil
    var hovered: ISAThemeKey?, pressed: ISAThemeKey?, held = Set<ISAThemeKey>()
    for b in allButtons where !b.isHidden && (b.isHovered || b.isPressed || b.isOn) {
      guard let k = themeKey(b) else { continue }
      if b.isHovered { hovered = k }
      if b.isPressed { pressed = k }
      if b.isOn, k != .fill { held.insert(k) }
    }
    if seekBar.hoverFraction != nil { hovered = .seek } else if volumeSlider.hoverFraction != nil { hovered = .volS }
    (e.hovered, e.pressed, e.held) = (hovered, pressed, held)
    e.pointer = hovered == nil ? nil : window.flatMap { themePoint(convert($0.mouseLocationOutsideOfEventStream, from: nil)) }
  }

  /// Icons and names glow with the control they are on.
  private func heatLabels() {
    guard let v = themeView else { return }
    let fire = v.engine.fire, iron = v.engine.iron, pale = v.engine.options.pale, u = v.unit
    let lab = ISABarPalette.hex(fire ? 0xEFE7DE : iron ? 0xF2EEE8 : 0xE1E8E4), p = v.engine.palette.c
    let accent = NSColor(srgbRed: p.x, green: p.y, blue: p.z, alpha: 1), hot = ISABarPalette.mix(.white, accent, iron ? 0.12 : 0.3)
    let dark = ISABarPalette.hex(0x060708), darkHot = ISABarPalette.hex(0x04213A)
    for b in allButtons where !b.isHidden {
      guard let k = themeKey(b) else { continue }
      let n = v.engine.now[k.index]
      // Steps too small to see are left out, so the text isn't drawn again for nothing.
      let heat = (n.heat * 50).rounded() / 50, onPale = pale && [0, 3].contains(v.engine.place(k)?.kind ?? 1)
      // The star has the marks' own light while a scene is being marked.
      let ink = k == .scene && b.isOn ? seekBar.sceneLook.art.line : n.tint.map { NSColor(srgbRed: $0.x, green: $0.y, blue: $0.z, alpha: 1) } ?? ISABarPalette.mix(onPale ? dark : lab, onPale ? darkHot : hot, CGFloat(heat))
      b.theme = .init(heat: heat, ink: ink, glow: accent, shade: (n.shade * 25).rounded() / 25, pale: onPale, down: CGFloat(n.press + n.dip) * u)
    }
  }

  private var clicked: (key: ISAThemeKey, at: CFTimeInterval)?
  private func themePressed(_ b: ISABarButton, at p: NSPoint) {
    guard let v = themeView, let k = themeKey(b) else { return }
    clicked = (k, CACurrentMediaTime())
    if k == .play { v.engine.turns() }
    v.engine.trigger(k, at: themePoint(p))
  }

  private func themeActed(_ b: ISABarButton) {
    guard let v = themeView, let k = themeKey(b) else { return }
    if k == .back || k == .fwd { v.engine.skipped(k == .fwd ? 1 : -1) }
    if let c = clicked, c.key == k, CACurrentMediaTime() - c.at < 1.5 { clicked = nil; return }
    guard window != nil, !isHiddenOrHasHiddenAncestor else { return }
    if k == .play { v.engine.playing = !state.paused }
    v.engine.trigger(k)
  }

  /// Shows a control's effect without doing its job (Settings, tests).
  func previewTheme(_ k: ISAThemeKey) {
    guard let e = themeView?.engine else { return }
    switch k {
    case .seek: seekBar.value = seekBar.value > 0.5 ? seekBar.value - 0.3 : seekBar.value + 0.3
    case .volS: volumeSlider.value = volumeSlider.value > 0.5 ? volumeSlider.value - 0.4 : volumeSlider.value + 0.4
    default: e.trigger(k)
    }
  }

  // MARK: Tests

  /// Every visible part's frame, for measuring gaps and widths (`isa-ui barframes <file>`).
  func report() -> String {
    layoutSubtreeIfNeeded()
    func line(_ name: String, _ r: NSRect) -> String { String(format: "%@ %.1f %.1f %.1f %.1f", name, r.minX, r.minY, r.width, r.height) }
    var out = ["design \(design.rawValue) scale \(String(format: "%.4f", s)) size \(bounds.width)x\(bounds.height)"]
    for (name, b) in [("play", playButton), ("back", backButton), ("forward", forwardButton), ("mute", muteButton)] where !b.isHidden { out.append(line(name, b.coreFrame)) }
    for i in ISABarItem.allCases where !items[i]!.isHidden { out.append(line(i.rawValue, items[i]!.coreFrame)) }
    out.append(line("seek", seekBar.bandFrame))
    if !volumeSlider.isHidden { out.append(line("volume", volumeSlider.bandFrame)) }
    for (name, v) in [("panel", panel as NSView), ("volumeBox", volumeBox), ("middle", middleCapsule), ("end", endCapsule),
                      ("elapsed", elapsedLabel), ("remaining", remainingLabel)] where !v.isHidden { out.append(line(name, v.frame)) }
    if !titleRow.isHidden {
      for (name, l) in [("title", titleLabel), ("subtitle", subtitleLabel), ("ends", endsLabel)] where !l.isHidden { out.append(line(name, l.frame) + " '" + l.stringValue + "'") }
      for (box, l) in badgeViews where !box.isHidden { out.append(line("badge", box.frame) + " '" + l.stringValue + "'") }
    }
    if !tip.isHidden { out.append(line("tip", tip.frame) + " alpha \(tip.alphaValue)") }
    return out.joined(separator: "\n") + "\n"
  }
}

/// A view that never takes the mouse.
final class ISABarPassthroughView: NSView {
  override init(frame: NSRect) { super.init(frame: frame); wantsLayer = true }
  required init?(coder: NSCoder) { fatalError() }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
