//
//  ISAThemeModel.swift
//  ISA Player
//
//  The character themes (Ghost Rider, Doom, Iron Man): what can be chosen, how it is saved, and the colours the
//  rest of the app takes from them. ISAThemeEngine moves things, ISAThemeView draws them.
//

import Cocoa

extension Notification.Name {
  static let isaThemeChanged = Notification.Name("com.isaplayer.app.themeChanged")
}

enum ISACharacter: String, CaseIterable {
  case gr, dd, im

  /// Everything a character is made of, as it was designed.
  private struct Kit {
    let name: String, about: String, symbol: String
    let start: [String: Double], sliders: [(key: String, dial: ISAThemeTables.Dial)], swatches: [(name: String, hex: String)], presets: [ISAThemeTables.Preset]
    let buttons: [ISAThemeTables.Effect], seek: [ISAThemeTables.Effect], volume: [ISAThemeTables.Effect], signature: [String: Int]
    /// The own colours offered first: the theme's and one control's.
    let colour: String, single: String
  }
  private static let kits: [ISACharacter: Kit] = [
    .gr: Kit(name: "Ghost Rider", about: "Hellfire, chains and ash", symbol: "flame",
             start: ISAThemeTables.grStart, sliders: ISAThemeTables.grSliders, swatches: ISAThemeTables.grSwatches, presets: ISAThemeTables.grPresets,
             buttons: ISAThemeTables.gr, seek: ISAThemeTables.grSeek, volume: ISAThemeTables.grVolume, signature: ISAThemeTables.grSignature, colour: "FF7A2A", single: "4F8CFF"),
    .dd: Kit(name: "Doom", about: "Green sorcery and iron", symbol: "shield.lefthalf.filled",
             start: ISAThemeTables.ddStart, sliders: ISAThemeTables.ddSliders, swatches: ISAThemeTables.ddSwatches, presets: ISAThemeTables.ddPresets,
             buttons: ISAThemeTables.dd, seek: ISAThemeTables.ddSeek, volume: ISAThemeTables.ddVolume, signature: ISAThemeTables.ddSignature, colour: "33E08A", single: "9B5CFF"),
    .im: Kit(name: "Iron Man", about: "Red armour, gold and arc light", symbol: "bolt.circle",
             start: ISAThemeTables.imStart, sliders: ISAThemeTables.imSliders, swatches: ISAThemeTables.imSwatches, presets: ISAThemeTables.imPresets,
             buttons: ISAThemeTables.im, seek: ISAThemeTables.imSeek, volume: ISAThemeTables.imVolume, signature: ISAThemeTables.imSignature, colour: "62C8FF", single: "FF9A3A")]
  private var kit: Kit { Self.kits[self]! }

  /// The themes to choose from, the plain bar first.
  static let choices: [ISACharacter?] = [nil] + allCases.map { $0 }

  var name: String { kit.name }
  var about: String { kit.about }
  var symbol: String { kit.symbol }
  var colour: String { kit.colour }
  var single: String { kit.single }
  var start: [String: Double] { kit.start }
  var sliders: [(key: String, dial: ISAThemeTables.Dial)] { kit.sliders }
  var swatches: [(name: String, hex: String)] { kit.swatches }
  var presets: [ISAThemeTables.Preset] { kit.presets }
  func effects(_ k: ISAThemeKey) -> [ISAThemeTables.Effect] { k == .seek ? kit.seek : k == .volS ? kit.volume : kit.buttons }
  func effect(_ k: ISAThemeKey, _ id: Int) -> ISAThemeTables.Effect { let l = effects(k); return l.first { $0.id == id } ?? l[0] }
  func signature(_ k: ISAThemeKey) -> Int { kit.signature[k.rawValue] ?? kit.buttons[0].id }
}

/// The controls, in the order the shader knows them (it has room for 16).
enum ISAThemeKey: String, CaseIterable {
  case vol, next, speed, isa, settings, back, play, fwd, audio, subs, fill, full, pip, volS, seek, scene

  var index: Int { Self.allCases.firstIndex(of: self)! }
  var isButton: Bool { self != .seek && self != .volS }

  init(_ item: ISABarItem) {
    self = switch item {
    case .audio: .audio
    case .subtitles: .subs
    case .speed: .speed
    case .isa: .isa
    case .fill: .fill
    case .fullScreen: .full
    case .pip: .pip
    case .next: .next
    case .settings: .settings
    case .scenes: .scene
    }
  }

  var name: String {
    switch self {
    case .vol: "Mute"
    case .next: "Next"
    case .speed: "Speed"
    case .isa: "Ask \(ISAAssistant.displayName)"
    case .settings: "Quick settings"
    case .back: "Back"
    case .play: "Play / pause"
    case .fwd: "Forward"
    case .audio: "Audio"
    case .subs: "Subtitles"
    case .fill: "Fill screen"
    case .full: "Full screen"
    case .pip: "Mini player"
    case .volS: "Volume slider"
    case .seek: "Timeline"
    case .scene: "Favorite scenes"
    }
  }
}

/// One control's effect and its dials.
struct ISAThemeControl: Equatable {
  var fx = 0
  var dur = 1.0, str = 1.0, reach = 1.0, glow = 1.0, sparks = 1.0, smoke = 1.0
  var delay = 0.0, echo = 0.0, gap = 0.4
  var curve = 0, mirror = false
  /// Own colour instead of the theme's.
  var colOn = false, col = "4F8CFF"
  var idle = true, idleL = 1.0
  var rspin = 1.0, rheat = 1.0
  /// The effects' own dials, by effect: kept when another effect is chosen.
  var sp: [Int: [Double]] = [:]

  static let dials: [String: WritableKeyPath<ISAThemeControl, Double>] = [
    "dur": \.dur, "str": \.str, "reach": \.reach, "glow": \.glow, "sparks": \.sparks, "smoke": \.smoke,
    "delay": \.delay, "echo": \.echo, "gap": \.gap, "idleL": \.idleL, "rspin": \.rspin, "rheat": \.rheat]
  static let curves = ["Natural", "Snappy", "Slow build", "Hang time"]

  init(_ c: ISACharacter, _ k: ISAThemeKey) {
    fx = c.signature(k)
    col = c.single
  }

  /// Dial `i` of effect `f`.
  func own(_ f: ISAThemeTables.Effect, _ i: Int) -> Double {
    guard i < f.dials.count else { return 1 }
    if let a = sp[f.id], i < a.count { return a[i] }
    return f.dials[i].start
  }

  mutating func setOwn(_ f: ISAThemeTables.Effect, _ i: Int, _ v: Double) {
    var a = f.dials.indices.map { own(f, $0) }
    guard i < a.count else { return }
    a[i] = v
    sp[f.id] = a
  }

  var json: [String: Any] {
    var o: [String: Any] = ["fx": fx, "curve": curve, "mirror": mirror ? 1 : 0, "colOn": colOn ? 1 : 0, "col": "#" + col.lowercased(), "idle": idle ? 1 : 0]
    for (k, p) in Self.dials { o[k] = self[keyPath: p] }
    o["sp"] = Dictionary(uniqueKeysWithValues: sp.map { (String($0.key), $0.value) })
    return o
  }

  /// Only known keys, valid effects and values within their dials' ranges are taken from saved or imported settings.
  mutating func take(_ j: [String: Any], _ c: ISACharacter, _ k: ISAThemeKey) {
    func n(_ key: String) -> Double? { (j[key] as? NSNumber)?.doubleValue }
    for (key, dial) in ISAThemeTables.shared { if let v = n(key), v.isFinite, let p = Self.dials[key] { self[keyPath: p] = min(dial.max, max(dial.min, v)) } }
    if let v = n("fx"), c.effects(k).contains(where: { Double($0.id) == v }) { fx = Int(v) }
    if let v = n("curve"), v.isFinite { curve = min(3, max(0, Int(v))) }
    if let v = n("mirror") { mirror = v != 0 }
    if let v = n("colOn") { colOn = v != 0 }
    if let v = n("idle") { idle = v != 0 }
    if let s = j["col"] as? String, let x = ISABarPalette.hex(s) { col = ISABarPalette.hexString(x) }
    for (id, values) in j["sp"] as? [String: Any] ?? [:] {
      guard let id = Int(id), let f = c.effects(k).first(where: { $0.id == id }), let a = values as? [NSNumber] else { continue }
      for (i, v) in a.enumerated() where i < f.dials.count && v.doubleValue.isFinite { setOwn(f, i, min(f.dials[i].max, max(f.dials[i].min, v.doubleValue))) }
    }
  }
}

/// Everything chosen for one theme.
struct ISAThemeOptions: Equatable {
  let character: ISACharacter
  /// The theme-wide values (flame height, smoke amount, …) by their short names.
  var v: [String: Double]
  /// Own theme colour, used when `cust` is set.
  var colour: String
  /// Iron Man's armour: lacquer and trim.
  var lacquer = ISAThemeTables.lacquers[0].hex, trim = ISAThemeTables.trims[0].hex
  var controls: [ISAThemeKey: ISAThemeControl]

  init(_ c: ISACharacter) {
    character = c
    v = c.start
    colour = c.colour
    controls = Dictionary(uniqueKeysWithValues: ISAThemeKey.allCases.map { ($0, ISAThemeControl(c, $0)) })
  }

  subscript(_ key: String) -> Double { get { v[key] ?? 0 } set { v[key] = newValue } }
  func control(_ k: ISAThemeKey) -> ISAThemeControl { controls[k] ?? ISAThemeControl(character, k) }
  var hex: String { self["cust"] != 0 ? colour : character.swatches[min(character.swatches.count - 1, max(0, Int(self["sw"])))].hex }

  /// Takes a preset's values and colours; the controls keep their effects.
  mutating func apply(_ p: ISAThemeTables.Preset) {
    p.values.forEach { v[$0.key] = $0.value }
    colour = p.colours["cc"] ?? colour
    lacquer = p.colours["lac"] ?? lacquer
    trim = p.colours["trim"] ?? trim
  }
  func matches(_ p: ISAThemeTables.Preset) -> Bool {
    p.values.allSatisfy { self[$0.key] == $0.value } && [("cc", colour), ("lac", lacquer), ("trim", trim)].allSatisfy { p.colours[$0.0] ?? $0.1 == $0.1 }
  }
  /// Pearl and other pale lacquers carry dark labels.
  var pale: Bool {
    guard character == .im, let c = ISABarPalette.hex(lacquer)?.usingColorSpace(.sRGB) else { return false }
    return 0.3 * c.redComponent + 0.55 * c.greenComponent + 0.15 * c.blueComponent > 0.75
  }
  /// What a small picture of the theme depends on besides its effects.
  var paint: String { "\(hex) \(Int(self["mix"]))" + (character == .im ? " \(lacquer) \(trim) \(["gloss", "flake", "wear", "detail", "out"].map { self[$0] })" : "") }

  var json: [String: Any] {
    var o: [String: Any] = v
    o["cc"] = "#" + colour.lowercased()
    if character == .im { o["lac"] = "#" + lacquer.lowercased(); o["trim"] = "#" + trim.lowercased() }
    o["ctl"] = Dictionary(uniqueKeysWithValues: controls.map { ($0.key.rawValue, $0.value.json) })
    return o
  }

  init(_ c: ISACharacter, json j: [String: Any]) {
    self.init(c)
    for (key, start) in c.start {
      guard let n = (j[key] as? NSNumber)?.doubleValue, n.isFinite else { continue }
      if let d = c.sliders.first(where: { $0.key == key })?.dial { v[key] = min(d.max, max(d.min, n)) }
      else { v[key] = min(9, max(0, n.rounded())) }
      if key == "sw", Int(v[key]!) >= c.swatches.count { v[key] = start }
    }
    func own(_ key: String) -> String? { (j[key] as? String).flatMap { ISABarPalette.hex($0) }.map { ISABarPalette.hexString($0) } }
    colour = own("cc") ?? colour
    lacquer = own("lac") ?? lacquer
    trim = own("trim") ?? trim
    for (name, value) in j["ctl"] as? [String: Any] ?? [:] {
      if let k = ISAThemeKey(rawValue: name), let d = value as? [String: Any] { controls[k]!.take(d, c, k) }
    }
  }
}

/// How the emission of a theme's fire or energy turns into colour: the strongest channel saturates first, then it whitens.
struct ISAThemePalette: Equatable {
  var e: SIMD3<Double>, w: SIMD3<Double>, s: Double, c: SIMD3<Double>

  /// Colour (0…1) at heat `t`.
  func at(_ t: Double) -> SIMD3<Double> {
    let t = max(0, t) + 1e-6
    return SIMD3(1 - exp(-s * w.x * pow(t, e.x)), 1 - exp(-s * w.y * pow(t, e.y)), 1 - exp(-s * w.z * pow(t, e.z)))
  }

  static func of(_ hex: String) -> ISAThemePalette {
    let n = (ISABarPalette.hex(hex) ?? .white).usingColorSpace(.sRGB) ?? .white
    var c = SIMD3(Double(n.redComponent), Double(n.greenComponent), Double(n.blueComponent))
    c /= max(c.max(), 0.01)
    return ISAThemePalette(e: 1.8 + 4.4 * (1 - c), w: 0.5 + 0.5 * c, s: 7, c: c)
  }

  static let fires = [ISAThemePalette(e: [2, 3.1, 5.6], w: [1, 1, 1], s: 7, c: [1, 0.42, 0.12]),
                      ISAThemePalette(e: [1.9, 4.6, 7.6], w: [0.85, 0.9, 0.8], s: 7, c: [1, 0.22, 0.08]),
                      ISAThemePalette(e: [4.6, 2.7, 2], w: [1, 1, 0.9], s: 7, c: [0.3, 0.52, 1])]
  static let doom = ISAThemePalette(e: [4, 2, 2.6], w: [0.3, 1, 0.45], s: 6.5, c: [0.18, 1, 0.5])

  static let arc = ISAThemePalette(e: [3.2, 1.7, 1.1], w: [0.8, 1, 1], s: 6, c: [0.45, 0.78, 1])

  static func theme(_ o: ISAThemeOptions) -> ISAThemePalette {
    let own = o["cust"] != 0, sw = Int(o["sw"])
    if o.character == .im {
      if !own, sw == 0 { return arc }
      var p = of(o.hex)
      p.s = 6.5
      return p
    }
    if o.character == .gr { return !own && sw < 3 ? fires[max(0, sw)] : of(o.hex) }
    if !own, sw == 0 { return doom }
    var p = of(o.hex)
    p.w = 0.3 + 0.7 * p.c
    p.s = 6.5
    return p
  }
}

/// The chosen theme and its settings, kept in the app's own preferences.
enum ISATheme {
  struct Saved { var name: String; var options: ISAThemeOptions }
  private static let d = UserDefaults.standard
  private static var cache: [ISACharacter: ISAThemeOptions] = [:]
  private static var savedCache: [Saved]?

  /// nil: the plain bar and panels.
  static var character: ISACharacter? {
    get { d.string(forKey: "isaTheme").flatMap(ISACharacter.init) }
    set {
      guard newValue != character else { return }
      d.set(newValue?.rawValue ?? "none", forKey: "isaTheme")
      changed()
    }
  }

  static var current: ISAThemeOptions? { character.map(options) }

  static func options(_ c: ISACharacter) -> ISAThemeOptions {
    if let o = cache[c] { return o }
    let j = d.string(forKey: "isaTheme.\(c.rawValue)").flatMap(object)
    let o = j.map { ISAThemeOptions(c, json: $0) } ?? ISAThemeOptions(c)
    cache[c] = o
    return o
  }

  static func set(_ o: ISAThemeOptions) {
    guard o != options(o.character) else { return }
    cache[o.character] = o
    d.set(text(o.json), forKey: "isaTheme.\(o.character.rawValue)")
    changed()
  }

  static func edit(_ c: ISACharacter, _ change: (inout ISAThemeOptions) -> Void) {
    var o = options(c)
    change(&o)
    set(o)
  }

  static func edit(_ c: ISACharacter, _ k: ISAThemeKey, _ change: (inout ISAThemeControl) -> Void) {
    edit(c) { o in var x = o.control(k); change(&x); o.controls[k] = x }
  }

  /// The theme's colour as an accent for buttons, sliders and panels; nil without a theme.
  static var palette: ISABarPalette? {
    guard let o = current, let c = ISABarPalette.hex(o.hex) else { return nil }
    return ISABarPalette(light: ISABarPalette.mix(c, .white, 0.35), mid: c, deep: ISABarPalette.mix(c, .black, 0.3))
  }

  /// Which preset the theme-wide values are, nil when changed.
  static func preset(_ o: ISAThemeOptions) -> Int? { o.character.presets.firstIndex(where: o.matches) }

  /// Less motion: still pictures instead of moving fire.
  static var reduceMotion: Bool {
    get { d.bool(forKey: "isaTheme.reduceMotion") }
    set { d.set(newValue, forKey: "isaTheme.reduceMotion"); changed() }
  }
  static var still: Bool { reduceMotion || !ISABarSlider.animationsOn || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  // MARK: Saved looks, sharing

  static let mostSaved = 12
  static var saved: [Saved] {
    get {
      if let s = savedCache { return s }
      let list = d.string(forKey: "isaTheme.saved").flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } as? [[String: Any]] ?? []
      let s: [Saved] = list.compactMap { j in
        guard let n = j["name"] as? String, let c = (j["th"] as? String).flatMap(ISACharacter.init), let o = j["data"] as? [String: Any] else { return nil }
        return Saved(name: n, options: ISAThemeOptions(c, json: o))
      }
      savedCache = s
      return s
    }
    set {
      let s = Array(newValue.prefix(mostSaved))
      savedCache = s
      d.set(text(s.map { ["name": $0.name, "th": $0.options.character.rawValue, "data": $0.options.json] as [String: Any] }), forKey: "isaTheme.saved")
      changed()
    }
  }

  static func export() -> String {
    text(["app": "ISA character studio", "version": 8, "theme": character?.rawValue ?? "none", "layout": ISABarDesign.layout.rawValue,
          "opts": Dictionary(uniqueKeysWithValues: ISACharacter.allCases.map { ($0.rawValue, options($0).json) })] as [String: Any], pretty: true)
  }

  /// Takes the settings in `s`; returns what to tell the user.
  static func take(_ s: String) -> (ok: Bool, message: String) {
    guard let j = object(s) else { return (false, "That text isn't a settings file.") }
    let src = j["opts"] as? [String: Any] ?? j
    let found = ISACharacter.allCases.compactMap { c in (src[c.rawValue] as? [String: Any]).map { ISAThemeOptions(c, json: $0) } }
    guard !found.isEmpty else { return (false, "No theme settings found in it.") }
    found.forEach(set)
    if let l = (j["layout"] as? String).flatMap(ISABarLayout.init) { ISABarDesign.layout = l }
    if let c = (j["theme"] as? String).flatMap(ISACharacter.init) { character = c }
    return (true, "Settings imported.")
  }

  private static func object(_ s: String) -> [String: Any]? { (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any] }
  private static func text(_ o: Any, pretty: Bool = false) -> String {
    (try? JSONSerialization.data(withJSONObject: o, options: pretty ? [.prettyPrinted, .sortedKeys] : [])).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
  }

  private static func changed() { NotificationCenter.default.post(name: .isaThemeChanged, object: nil) }

  // MARK: Which dials to offer

  /// How a control is built in the current layout: decides which dials would show a difference.
  enum Shape { case plate, cell, ring, disc }

  /// Keys of the shared dials, and "0", "1"… for the effect's own.
  static func dials(_ c: ISACharacter, _ k: ISAThemeKey, _ f: ISAThemeTables.Effect, _ shape: Shape, smallDisc: Bool = false) -> [String] {
    let id = (k == .seek ? "T" : k == .volS ? "V" : "") + String(f.id)
    func ok(_ n: String) -> Bool {
      let key = "\(c.rawValue):\(id):\(n)"
      if ISAThemeTables.hidden.contains(key) { return false }
      guard k.isButton else { return true }
      if shape != .plate, ISAThemeTables.platesOnly.contains(key) { return false }
      if shape == .ring, ISAThemeTables.notOnRings.contains(key) { return false }
      if shape == .disc, ISAThemeTables.notOnPlay.contains(key) || (smallDisc && c == .gr && n == "rspin") { return false }
      return true
    }
    var out = ["dur", "glow"]
    if f.uses.contains("reach") || (k == .seek && f.id != 34) { out.append("reach") }
    out += ["sparks", "smoke"].filter(f.uses.contains) + f.dials.indices.map(String.init)
    if k == .play { out += ["rspin", "rheat"] }
    return out.filter(ok)
  }

  static func text(_ v: Double, _ format: String, window: Double = 1) -> String {
    switch format {
    case "%": "\(Int((v * 100).rounded()))%"
    case "x": String(format: "%.2f×", v)
    case "x9": String(format: "%.2f×", v / 9)
    case "s": String(format: "%.2f s", v)
    case "n": "\(Int(v.rounded()))"
    case "deg": "\(Int(v.rounded()))°"
    case "wind": abs(v) < 0.04 ? "Still" : (v < 0 ? "Left " : "Right ") + "\(Int((abs(v) * 100).rounded()))%"
    case "dur": String(format: "%.2f s", window * v)
    default: String(format: "%.2f", v)
    }
  }
}
