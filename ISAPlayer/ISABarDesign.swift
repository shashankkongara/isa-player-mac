//
//  ISABarDesign.swift
//  ISA Player
//
//  The playback bar's look: which of the four layouts is used, and the settings of each one
//  (colour, theme, sizes, glow, which buttons it shows and where). Every layout keeps its own
//  settings. Saved in the preferences as `isaBarLayout` and `isaBarStyle.<layout>` (JSON).
//
//  ISABarFace draws a design, ISAControlBar connects it to the player and SettingsPageBar edits it.
//

import Cocoa

extension Notification.Name {
  /// The layout or one of its settings changed.
  /// The window has its new size: buttons that waited may change their face now.
  static let isaBarSwapsReleased = Notification.Name("com.isaplayer.app.barSwapsReleased")
  static let isaBarDesignChanged = Notification.Name("com.isaplayer.app.barDesignChanged")
}

// MARK: - Layouts and buttons

enum ISABarLayout: String, CaseIterable {
  case pill, info, panel, capsules

  var name: String {
    switch self {
    case .pill: "Slim pill"
    case .info: "Info bar"
    case .panel: "Labelled panel"
    case .capsules: "Grouped capsules"
    }
  }

  var summary: String {
    switch self {
    case .pill: "Seek bar floating above a slim pill of buttons"
    case .info: "Title and badges, play in the exact centre, labelled boxes"
    case .panel: "One floating panel, a name under every button"
    case .capsules: "Title and badges, buttons grouped in capsules"
    }
  }

  /// Layouts that show the film's title, badges and "Ends at" over a dark fade (no floating panel).
  var hasTitleRow: Bool { self == .info || self == .capsules }

  /// Where movable buttons can sit, in the order they are listed in Settings.
  var zoneNames: [String] {
    switch self {
    case .pill, .panel: ["Left side", "Right side"]
    case .info: ["Top right", "Left side", "Right side"]
    case .capsules: ["Next to play", "Middle capsule", "Right capsule"]
    }
  }

  var defaultZones: [[ISABarItem]] {
    switch self {
    case .pill: [[.audio, .subtitles], [.speed, .isa, .scenes, .fill, .settings, .fullScreen, .pip, .next]]
    case .info: [[.scenes], [.next, .speed, .isa, .settings], [.audio, .pip, .subtitles, .fill, .fullScreen]]
    case .panel: [[.subtitles, .audio, .speed], [.isa, .scenes, .fill, .pip, .fullScreen, .next, .settings]]
    case .capsules: [[.next], [.audio, .subtitles, .speed], [.isa, .scenes, .fill, .fullScreen, .pip, .settings]]
    }
  }

  var defaultHidden: Set<ISABarItem> {
    switch self {
    case .pill: [.pip, .next]
    case .info: [.pip]
    case .panel: [.next, .settings]
    case .capsules: [.pip, .settings]
    }
  }
}

/// The buttons that can be moved, shown or hidden. (Play, skips and volume are always there.)
enum ISABarItem: String, CaseIterable, Codable {
  case audio, subtitles, speed, isa, fill, fullScreen, pip, next, settings, scenes

  var name: String {
    switch self {
    case .audio: "Audio"
    case .subtitles: "Subtitles"
    case .speed: "Speed"
    case .isa: "Ask \(ISAAssistant.displayName)"
    case .fill: "Fill screen"
    case .fullScreen: "Full screen"
    case .pip: "Mini player"
    case .next: "Next"
    case .settings: "Quick settings"
    case .scenes: "Favorite scenes"
    }
  }

  var glyph: ISABarGlyph {
    switch self {
    case .audio: .audio
    case .subtitles: .subtitles
    case .speed: .speed
    case .isa: .isa
    case .fill: .fillArrows(on: false)
    case .fullScreen: .fullScreen
    case .pip: .pip
    case .next: .next
    case .settings: .settings
    case .scenes: .scene(on: false)
    }
  }

  /// The first to go when the window is too narrow for all of them.
  static let dropOrder: [ISABarItem] = [.settings, .pip, .next, .speed, .scenes, .fill, .isa, .audio, .subtitles, .fullScreen]
}

// MARK: - Colours

/// Accent colours: light end, middle and deep end of the seek bar and the play button.
struct ISABarPalette: Equatable {
  var light: NSColor
  var mid: NSColor
  var deep: NSColor
  /// Where `mid` sits on the seek bar (0…1).
  var midAt: CGFloat = 0.6

  static func hex(_ v: Int) -> NSColor {
    NSColor(srgbRed: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
  }

  static func hex(_ s: String) -> NSColor? {
    let t = s.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
    guard t.count == 6, let v = Int(t, radix: 16) else { return nil }
    return hex(v)
  }

  static func hexString(_ c: NSColor) -> String {
    guard let s = c.usingColorSpace(.sRGB) else { return "0A84FF" }
    func b(_ x: CGFloat) -> Int { Int((min(1, max(0, x)) * 255).rounded()) }
    return String(format: "%02X%02X%02X", b(s.redComponent), b(s.greenComponent), b(s.blueComponent))
  }

  static func mix(_ a: NSColor, _ b: NSColor, _ f: CGFloat) -> NSColor {
    guard let x = a.usingColorSpace(.sRGB), let y = b.usingColorSpace(.sRGB) else { return a }
    func m(_ p: CGFloat, _ q: CGFloat) -> CGFloat { p + (q - p) * f }
    return NSColor(srgbRed: m(x.redComponent, y.redComponent), green: m(x.greenComponent, y.greenComponent),
                   blue: m(x.blueComponent, y.blueComponent), alpha: m(x.alphaComponent, y.alphaComponent))
  }

  static func luminance(_ c: NSColor) -> CGFloat {
    guard let s = c.usingColorSpace(.sRGB) else { return 0 }
    return 0.2126 * s.redComponent + 0.7152 * s.greenComponent + 0.0722 * s.blueComponent
  }

  /// Icon on the play button: white, or dark when the accent is nearly white.
  var onAccent: NSColor {
    ISABarPalette.luminance(ISABarPalette.mix(mid, deep, 0.35)) > 0.72 ? ISABarPalette.hex(0x10131A) : .white
  }
  /// Favorite scenes on the seek bar: gold, or pink when the bar itself is orange or yellow; darker on a light panel.
  func scene(onLight: Bool) -> NSColor {
    var close = false
    if let c = mid.usingColorSpace(.sRGB), c.saturationComponent > 0.25 {
      let d = abs(c.hueComponent * 360 - 43)
      close = min(d, 360 - d) < 40
    }
    let c = ISABarPalette.hex(close ? 0xFF4FA3 : 0xFFC83D)
    return onLight ? ISABarPalette.mix(c, .black, 0.25) : c
  }
  /// Solid accent for ticks and switches.
  var solid: NSColor { ISABarPalette.mix(mid, deep, 0.25) }

  static let presets: [(id: String, name: String, palette: ISABarPalette)] = [
    ("blue", "Blue", .init(light: hex(0x5AC8FA), mid: hex(0x0A84FF), deep: hex(0x4B6BFF), midAt: 0.7)),
    ("ember", "Ember", .init(light: hex(0xFFB56B), mid: hex(0xFF6B35), deep: hex(0xFF455C))),
    ("red", "Red", .init(light: hex(0xFF8A7A), mid: hex(0xE5382D), deep: hex(0xC2183F))),
    ("rose", "Rose", .init(light: hex(0xFFB0D0), mid: hex(0xFF5C9A), deep: hex(0xD9488F))),
    ("violet", "Violet", .init(light: hex(0xC9AEFF), mid: hex(0x8B5CF6), deep: hex(0x5E5CE6))),
    ("green", "Green", .init(light: hex(0x8DF0C2), mid: hex(0x22C58B), deep: hex(0x0E9F8E))),
    ("gold", "Gold", .init(light: hex(0xFFE39A), mid: hex(0xF5B301), deep: hex(0xE08600))),
    ("white", "White", .init(light: hex(0xFFFFFF), mid: hex(0xEEF2F8), deep: hex(0xD3DCEA))),
  ]

  /// The two title layouts were drawn with a slightly lighter blue than the two panel layouts.
  static let brightBlue = ISABarPalette(light: hex(0x7FE0FF), mid: hex(0x38A8FF), deep: hex(0x2F6BFF), midAt: 0.55)

  static func custom(_ start: NSColor, _ end: NSColor) -> ISABarPalette {
    .init(light: start, mid: mix(start, end, 0.6), deep: end, midAt: 0.6)
  }
}

/// Surface colours of the panel, boxes and capsules.
enum ISABarTheme: String, CaseIterable {
  case original, black, graphite, tinted, light

  var name: String {
    switch self {
    case .original: "Original"
    case .black: "Black"
    case .graphite: "Graphite"
    case .tinted: "Tinted with the accent"
    case .light: "Light"
    }
  }

  /// Top and bottom colour of a floating panel.
  func panel(_ p: ISABarPalette) -> (NSColor, NSColor) {
    switch self {
    case .original: (NSColor(srgbRed: 18/255, green: 28/255, blue: 48/255, alpha: 0.88), NSColor(srgbRed: 8/255, green: 13/255, blue: 26/255, alpha: 0.92))
    case .black: (NSColor(white: 0.03, alpha: 0.86), NSColor(white: 0, alpha: 0.92))
    case .graphite: (NSColor(srgbRed: 48/255, green: 50/255, blue: 56/255, alpha: 0.84), NSColor(srgbRed: 25/255, green: 26/255, blue: 30/255, alpha: 0.90))
    case .tinted: (ISABarPalette.mix(p.deep, .black, 0.66).withAlphaComponent(0.82), ISABarPalette.mix(p.deep, .black, 0.84).withAlphaComponent(0.88))
    case .light: (NSColor(srgbRed: 250/255, green: 251/255, blue: 253/255, alpha: 0.90), NSColor(srgbRed: 229/255, green: 233/255, blue: 240/255, alpha: 0.92))
    }
  }

  /// Boxes of the info bar (`capsule` false) and the capsules: fill and edge.
  func surface(_ p: ISABarPalette, capsule: Bool) -> (NSColor, NSColor) {
    switch self {
    case .original:
      capsule ? (NSColor(srgbRed: 20/255, green: 22/255, blue: 26/255, alpha: 0.62), NSColor(white: 1, alpha: 0.18))
              : (NSColor(white: 1, alpha: 0.07), NSColor(white: 1, alpha: 0.24))
    case .black: (NSColor(white: 0, alpha: 0.72), NSColor(white: 1, alpha: 0.16))
    case .graphite: (NSColor(srgbRed: 52/255, green: 54/255, blue: 60/255, alpha: 0.82), NSColor(white: 1, alpha: 0.14))
    case .tinted: (ISABarPalette.mix(p.deep, .black, 0.62).withAlphaComponent(0.72), p.light.withAlphaComponent(0.34))
    case .light: (NSColor(srgbRed: 246/255, green: 248/255, blue: 251/255, alpha: 0.90), NSColor(white: 1, alpha: 0.9))
    }
  }

  /// Icons and text on a surface.
  var ink: NSColor { self == .light ? ISABarPalette.hex(0x10141C) : .white }
  /// Names next to a value, labels under icons.
  func softInk(panel: Bool) -> NSColor {
    self == .light ? ISABarPalette.hex(0x4A5361) : panel ? ISABarPalette.hex(0xC4D3E6) : ISABarPalette.hex(0xC3C8CE)
  }
}

// MARK: - Look of the buttons

/// Look of the bar's buttons, for all of them or for one. A colour is "auto" (as designed), "accent"
/// (the bar's colour) or a code like "FF8800"; the background can also be "clear" (a see-through box) or "none".
struct ISABarButtonLook: Codable, Equatable {
  var fill = "auto"
  /// Strength of the background and of the outline, 0…1; nil = as designed.
  var opacity: Double?
  var outline: Double?
  var icon = "auto"
  var text = "auto"
  /// "default", "rounded", "serif" or "monospaced".
  var font = "default"
  /// "auto", "light", "regular", "medium", "semibold" or "bold".
  var weight = "auto"
  /// Line thickness of the icons, size of icons and text; 1 = as designed.
  var iconLine = 1.0
  var iconSize = 1.0
  var textSize = 1.0

  static let lineRange = 0.5...1.6
  static let scaleRange = 0.7...1.3

  init() {}

  /// Values another version didn't know get the default.
  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    func text(_ k: CodingKeys, _ d: String) -> String { (try? c.decodeIfPresent(String.self, forKey: k)).flatMap { $0 } ?? d }
    func number(_ k: CodingKeys) -> Double? { (try? c.decodeIfPresent(Double.self, forKey: k)).flatMap { $0 } }
    func within(_ k: CodingKeys, _ r: ClosedRange<Double>) -> Double { number(k).map { min(r.upperBound, max(r.lowerBound, $0)) } ?? 1 }
    fill = text(.fill, "auto")
    opacity = number(.opacity).map { min(1, max(0, $0)) }
    outline = number(.outline).map { min(1, max(0, $0)) }
    icon = text(.icon, "auto")
    self.text = text(.text, "auto")
    font = text(.font, "default")
    weight = text(.weight, "auto")
    iconLine = within(.iconLine, Self.lineRange)
    iconSize = within(.iconSize, Self.scaleRange)
    textSize = within(.textSize, Self.scaleRange)
  }

  var fontDesign: NSFontDescriptor.SystemDesign {
    ["rounded": .rounded, "serif": .serif, "monospaced": .monospaced][font] ?? .default
  }
  var fontWeight: NSFont.Weight? {
    ["light": .light, "regular": .regular, "medium": .medium, "semibold": .semibold, "bold": .bold][weight]
  }
}

// MARK: - One layout's settings

struct ISABarStyle: Codable, Equatable {
  /// A preset's id or "custom".
  var accent = "blue"
  var customStart = "7FE0FF"
  var customEnd = "2F6BFF"
  /// How the second colour followed the first when the mix was made (ISABarHarmony).
  var customRule = "close"
  var theme = ISABarTheme.original.rawValue
  /// Strength of the panel / boxes / dark fade behind the controls, 1 = as designed.
  var background = 1.0
  /// 0 off, 1 the small glow of the design, up to 2.
  var glow = 1.0
  /// Light moving along the seek bar and the panel's edge.
  var movingLight = true

  var size = 1.0
  var buttonSize = 1.0
  var playSize = 1.0
  var seekThickness = 1.0
  var barWidth = 1.0
  var volumeLength = 1.0
  /// Distance from the bottom edge, 1 = as designed.
  var bottomGap = 1.0
  /// 1 = as designed, 0 = square corners.
  var roundness = 1.0

  var labels = true
  var title = true
  var badges = true
  var endsAt = true
  var chapters = true
  var volumeSlider = true
  /// The three big buttons in the middle of the picture.
  var centreButtons = false
  /// Subtitles move above the bar while it shows.
  var liftSubtitles = true

  /// Look of all buttons, and of single ones that differ (by the button's id).
  var buttonLook = ISABarButtonLook()
  var ownLooks: [String: ISABarButtonLook] = [:]
  /// Buttons that are on (Fill screen, an open panel): "accent", "white" or a colour code.
  var litColor = "accent"

  var zones: [[ISABarItem]] = []
  var hidden: Set<ISABarItem> = []

  init(for layout: ISABarLayout) {
    // The user's own choices of 20 Dec 2026: blue to teal, a little more glow, the info bar smaller with bigger buttons.
    (accent, customStart, customEnd, customRule) = ("custom", "1A40FB", "00E0DC", "free")
    glow = 1.2
    movingLight = !layout.hasTitleRow
    if layout == .info { (size, buttonSize, playSize, seekThickness) = (0.75, 1.1, 1.2, 1.55) }
    if layout == .panel { (size, barWidth, bottomGap) = (0.7, 1.15, 1.35) }
    zones = layout.defaultZones
    hidden = layout.defaultHidden
  }

  /// Settings saved by another version may miss a value or a button: those get the default.
  init(saved data: Data, for layout: ISABarLayout) {
    let fallback = ISABarStyle(for: layout)
    self = fallback
    guard let saved = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
          let baseData = try? JSONEncoder().encode(fallback),
          var merged = (try? JSONSerialization.jsonObject(with: baseData)) as? [String: Any] else { return }
    for (key, value) in saved where merged[key] != nil {
      if key == "zones" || key == "hidden" { continue }
      merged[key] = value
    }
    if let mergedData = try? JSONSerialization.data(withJSONObject: merged),
       let style = try? JSONDecoder().decode(ISABarStyle.self, from: mergedData) { self = style }
    let known = { (names: [String]) in names.compactMap { ISABarItem(rawValue: $0) } }
    if let h = saved["hidden"] as? [String] { hidden = Set(known(h)) }
    if let z = saved["zones"] as? [[String]] { zones = z.map(known) }
    // Colours picked before the second one could follow the first were both chosen by hand.
    if accent == "custom", saved["customRule"] == nil { customRule = "free" }
    tidy(for: layout)
  }

  private mutating func tidy(for layout: ISABarLayout) {
    let count = layout.zoneNames.count
    if zones.count != count { zones = layout.defaultZones; hidden = layout.defaultHidden }
    var seen = Set<ISABarItem>()
    zones = zones.map { $0.filter { seen.insert($0).inserted } }
    for (z, items) in layout.defaultZones.enumerated() {
      // A button that is new since the layout was saved stays hidden, except the scenes': it is the only sign of a scene being marked.
      for item in items where !seen.contains(item) { zones[z].append(item); if item != .scenes { hidden.insert(item) } }
    }
    func clamp(_ v: inout Double, _ r: ClosedRange<Double>) { v = v.isFinite ? min(r.upperBound, max(r.lowerBound, v)) : 1 }
    clamp(&background, Self.backgroundRange); clamp(&glow, Self.glowRange); clamp(&size, Self.sizeRange)
    clamp(&buttonSize, Self.buttonRange); clamp(&playSize, Self.playRange); clamp(&seekThickness, Self.seekRange)
    clamp(&barWidth, Self.widthRange); clamp(&volumeLength, Self.volumeRange); clamp(&bottomGap, Self.gapRange)
    clamp(&roundness, 0...1)
  }

  static let backgroundRange = 0.3...1.2
  static let glowRange = 0.0...2.0
  static let sizeRange = 0.7...1.3
  static let buttonRange = 0.8...1.2
  static let playRange = 0.8...1.2
  static let seekRange = 0.5...2.0
  static let widthRange = 0.75...1.15
  static let volumeRange = 0.5...1.5
  static let gapRange = 0.2...3.0

  func visible(_ zone: Int) -> [ISABarItem] { zones[zone].filter { !hidden.contains($0) } }

  func palette(for layout: ISABarLayout) -> ISABarPalette {
    if accent == "custom" {
      return .custom(ISABarPalette.hex(customStart) ?? ISABarPalette.brightBlue.light, ISABarPalette.hex(customEnd) ?? ISABarPalette.brightBlue.deep)
    }
    if accent == "blue", layout.hasTitleRow { return ISABarPalette.brightBlue }
    return (ISABarPalette.presets.first { $0.id == accent } ?? ISABarPalette.presets[0]).palette
  }

  var themeValue: ISABarTheme { ISABarTheme(rawValue: theme) ?? .original }

  func look(for item: ISABarItem?) -> ISABarButtonLook { item.flatMap { ownLooks[$0.rawValue] } ?? buttonLook }

  /// Change the look of one button, or of all that have none of their own (nil).
  mutating func editLook(of item: ISABarItem?, _ change: (inout ISABarButtonLook) -> Void) {
    var l = look(for: item)
    change(&l)
    if let item { ownLooks[item.rawValue] = l == buttonLook ? nil : l } else { buttonLook = l }
  }

  /// Put a button into a group, before its `index`-th shown button; nil hides it (it keeps its place for later).
  mutating func place(_ item: ISABarItem, in zone: Int?, at index: Int) {
    guard let zone, zones.indices.contains(zone) else { hidden.insert(item); return }
    hidden.remove(item)
    for z in zones.indices { zones[z].removeAll { $0 == item } }
    let shown = visible(zone)
    if shown.indices.contains(index), let i = zones[zone].firstIndex(of: shown[index]) {
      zones[zone].insert(item, at: i)
    } else {
      let end = shown.last.flatMap { zones[zone].firstIndex(of: $0) }.map { $0 + 1 } ?? 0
      zones[zone].insert(item, at: end)
    }
  }

  /// Take over another layout's colour and theme, keeping sizes and buttons.
  mutating func takeColours(from o: ISABarStyle) {
    (accent, customStart, customEnd, customRule) = (o.accent, o.customStart, o.customEnd, o.customRule)
    (theme, background, glow) = (o.theme, o.background, o.glow)
    (buttonLook, ownLooks, litColor) = (o.buttonLook, o.ownLooks, o.litColor)
  }
}

// MARK: - The current design

enum ISABarDesign {
  private static let d = UserDefaults.standard
  private static var styles: [ISABarLayout: ISABarStyle] = [:]

  static var layout: ISABarLayout {
    get { ISABarLayout(rawValue: d.string(forKey: "isaBarLayout") ?? "") ?? .info }
    set {
      guard newValue != layout else { return }
      d.set(newValue.rawValue, forKey: "isaBarLayout")
      changed()
    }
  }

  static func style(_ layout: ISABarLayout) -> ISABarStyle {
    if let s = styles[layout] { return s }
    let saved = d.string(forKey: "isaBarStyle.\(layout.rawValue)")?.data(using: .utf8)
    let s = saved.map { ISABarStyle(saved: $0, for: layout) } ?? ISABarStyle(for: layout)
    styles[layout] = s
    return s
  }

  static func set(_ style: ISABarStyle, for layout: ISABarLayout) {
    guard style != self.style(layout) else { return }
    styles[layout] = style
    let key = "isaBarStyle.\(layout.rawValue)"
    if style == ISABarStyle(for: layout) {
      d.removeObject(forKey: key)
    } else if let data = try? JSONEncoder().encode(style), let text = String(data: data, encoding: .utf8) {
      d.set(text, forKey: key)
    }
    changed()
  }

  static func edit(_ layout: ISABarLayout? = nil, _ change: (inout ISABarStyle) -> Void) {
    let l = layout ?? self.layout
    var s = style(l)
    change(&s)
    set(s, for: l)
  }

  static func reset(_ layout: ISABarLayout) { set(ISABarStyle(for: layout), for: layout) }

  static var current: ISABarStyle { style(layout) }
  static var palette: ISABarPalette { current.palette(for: layout) }

  private static func changed() {
    NotificationCenter.default.post(name: .isaBarDesignChanged, object: nil)
  }
}
