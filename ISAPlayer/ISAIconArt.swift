//
//  ISAIconArt.swift
//  ISA Player
//
//  One app icon's artwork, and what the user changed about it. The files in ISAPlayer/AppIcons have a fixed form
//  (isa-lab/app-icons/make.py): groups "glow", "shape" and "light" (its "spot" sits on the edge of the shape), the gradient "bg"
//  behind them and "c" for the glow. A change is made in the text of the file, so every size stays sharp.
//

import Cocoa

/// What the user changed about one icon. nil and the starting values mean: as it was designed.
struct ISAIconStyle: Codable, Equatable {
  var hue = 0.0          // degrees round the colour wheel, for everything
  var vivid = 1.0
  var bright = 0.0       // -1…1
  var glowHue = 0.0      // degrees on top of `hue`
  var glow: Double?      // 0…2
  var light: Double?     // 0…1.5
  var spot: Double?      // 0…1 round the edge
  var background: String?
  var size = 1.0
  var tilt = 0.0         // degrees
  var moves: [String] = []
  var speed = 0.5
  var always = true

  init() {}
  init(from d: Decoder) throws {
    let c = try d.container(keyedBy: CodingKeys.self), z = ISAIconStyle()
    func get<T: Decodable>(_ k: CodingKeys, _ or: T) -> T { ((try? c.decodeIfPresent(T.self, forKey: k)) ?? nil) ?? or }
    hue = get(.hue, z.hue); vivid = get(.vivid, z.vivid); bright = get(.bright, z.bright); glowHue = get(.glowHue, z.glowHue)
    glow = (try? c.decodeIfPresent(Double.self, forKey: .glow)) ?? nil
    light = (try? c.decodeIfPresent(Double.self, forKey: .light)) ?? nil
    spot = (try? c.decodeIfPresent(Double.self, forKey: .spot)) ?? nil
    background = (try? c.decodeIfPresent(String.self, forKey: .background)) ?? nil
    size = get(.size, z.size); tilt = get(.tilt, z.tilt); moves = get(.moves, z.moves); speed = get(.speed, z.speed); always = get(.always, z.always)
  }

  /// The same look standing still.
  var still: ISAIconStyle {
    var s = self
    (s.moves, s.speed, s.always) = ([], 0.5, true)
    return s
  }
}

/// The animations; any of them can run together.
enum ISAIconMove: String, CaseIterable {
  case breathe, circle, shine, twinkle, colours, sway
  var name: String {
    switch self {
    case .breathe: return "Breathing glow"
    case .circle: return "Circling light"
    case .shine: return "Shine"
    case .twinkle: return "Sparkles"
    case .colours: return "Colour cycle"
    case .sway: return "Sway"
    }
  }
  var about: String {
    switch self {
    case .breathe: return "The glow swells and fades"
    case .circle: return "The light runs round the edge"
    case .shine: return "A band of light sweeps across"
    case .twinkle: return "Small stars flash on the edge"
    case .colours: return "All the colours of the wheel, one after the other"
    case .sway: return "The shape rocks gently"
    }
  }
}

final class ISAIconArt {
  private let gradients: [(id: String, text: String)]
  private let otherDefs: String
  private let glow, shape, light, veil: String
  private let outline: [Double]
  let glowStrength, lightStrength, spot: Double
  let accent: String

  init?(id: String) {
    guard let url = Bundle.main.url(forResource: id, withExtension: "svg", subdirectory: "AppIcons"), let s = try? String(contentsOf: url, encoding: .utf8) else { return nil }
    func between(_ a: String, _ b: String, last: Bool = false) -> String? {
      guard let x = s.range(of: a), let y = s.range(of: b, options: last ? .backwards : [], range: x.upperBound..<s.endIndex) else { return nil }
      return String(s[x.upperBound..<y.lowerBound])
    }
    guard let defs = between("<defs>", "</defs>"), let glowAll = between("<g id=\"glow\" opacity=\"", "</g><g id=\"shape\">"),
          let shape = between("<g id=\"shape\">", "</g><g id=\"light\""), let lightAll = between("<g id=\"light\" opacity=\"", "</g></g></g></svg>", last: true),
          let outline = between("data-outline=\"", "\"")?.split(separator: ",").compactMap({ Double($0) }), outline.count == 4,
          let spot = between("data-spot=\"", "\"").flatMap(Double.init), let accent = between("data-accent=\"", "\"") else { return nil }
    /// "0.5">rest: the strength, and what follows the next ">".
    func split(_ t: String) -> (Double, String) {
      let q = t.firstIndex(of: "\"") ?? t.startIndex
      return (Double(t[..<q]) ?? 1, String(t[t.index(q, offsetBy: 2)...]))
    }
    let g = split(glowAll), cover = "<rect width=\"1024\" height=\"1024\" fill=\"url(#vl)\"/>"
    glowStrength = g.0
    // The veil hides part of a glow (Crescent). It is cut out of the glow, not painted over it, so it goes with any background.
    veil = g.1.contains(cover) ? cover : ""
    glow = g.1.replacingOccurrences(of: cover, with: "")
    let l = split(lightAll)
    lightStrength = l.0
    // Without the <g id="spot" transform="…"> it starts with: the place is worked out here.
    light = l.1.range(of: ">").map { String(l.1[$0.upperBound...]) } ?? ""
    (self.shape, self.outline, self.spot, self.accent) = (shape, outline, spot, accent)
    var kept: [(String, String)] = [], rest = defs
    let find = try! NSRegularExpression(pattern: "<(linear|radial)Gradient id=\"(\\w+)\".*?</\\1Gradient>")
    for m in find.matches(in: defs, range: NSRange(defs.startIndex..., in: defs)) {
      guard let whole = Range(m.range, in: defs), let id = Range(m.range(at: 2), in: defs) else { continue }
      let text = String(defs[whole])
      kept.append((String(defs[id]), text))
      rest = rest.replacingOccurrences(of: text, with: "")
    }
    (gradients, otherDefs) = (kept, rest)
  }

  /// The icon in layers from back to front, as SVG text, `phase` (0…1) into its animation. The glow is most of the work and has no
  /// sharp edge, so ISAAppIcon draws it small; `veil` is cut out of it.
  struct Layers { let back: String; let glow, veil: String?; let front: String }

  func layers(_ s: ISAIconStyle, phase p: Double? = nil) -> Layers {
    let moves = p == nil ? [] : Set(s.moves.compactMap(ISAIconMove.init)), p = p ?? 0, wave = sin(2 * .pi * p), swell = (1 - cos(2 * .pi * p)) / 2
    let hue = s.hue + (moves.contains(.colours) ? 360 * p : 0)
    var glowNow = s.glow ?? glowStrength, lightNow = s.light ?? lightStrength, spotNow = s.spot ?? spot, tilt = s.tilt, size = s.size
    if moves.contains(.breathe) { glowNow = max(glowNow, 0.8) * (0.3 + 1.3 * swell); size *= 1 + 0.02 * swell }
    if moves.contains(.circle) { lightNow = max(lightNow, 0.9); spotNow += p }
    if moves.contains(.sway) { tilt += 9 * wave }

    let main = { (t: String) in ISAIconColour.turn(t, hue: hue, vivid: s.vivid, bright: s.bright) }
    let glowing = { (t: String) in ISAIconColour.turn(t, hue: hue + s.glowHue, vivid: s.vivid, bright: s.bright) }
    var defs = otherDefs
    for g in gradients {
      switch g.id {
      case "bg":
        if let own = s.background.flatMap({ ISABarPalette.hex($0) }) {
          let hex = { (c: NSColor) in "#" + ISABarPalette.hexString(c) }
          defs += "<radialGradient id=\"bg\" cx=\"0.5\" cy=\"0.42\" r=\"0.75\"><stop offset=\"0\" stop-color=\"\(hex(ISABarPalette.mix(own, .white, 0.16)))\"/>"
            + "<stop offset=\"0.5\" stop-color=\"\(hex(own))\"/><stop offset=\"1\" stop-color=\"\(hex(ISABarPalette.mix(own, .black, 0.38 - 0.28 * ISABarPalette.luminance(own))))\"/></radialGradient>"
        } else { defs += ISAIconColour.turn(g.text, hue: hue, vivid: s.vivid, bright: 0) }
      case "c": defs += glowing(g.text)
      default: defs += main(g.text)
      }
    }
    var halo: String?
    if glowNow > 0.005 {
      let g = glowing(glow)
      halo = "<g opacity=\"\(f(min(1, glowNow)))\">\(g)</g>" + (glowNow > 1.01 ? "<g opacity=\"\(f(min(1, glowNow - 1)))\">\(g)</g>" : "")
    }
    var art = main(shape), top = ""
    if moves.contains(.shine), p < 0.5 {
      let x = -140 + 1240 * p * 2
      // One soft band, leaning like a reflection: the gradient runs across it.
      defs += "<linearGradient id=\"sh\" gradientUnits=\"userSpaceOnUse\" x1=\"\(f(x - 130))\" y1=\"458\" x2=\"\(f(x + 130))\" y2=\"566\"><stop offset=\"0\" stop-color=\"#fff\" stop-opacity=\"0\"/>"
        + "<stop offset=\"0.5\" stop-color=\"#fff\" stop-opacity=\"0.6\"/><stop offset=\"1\" stop-color=\"#fff\" stop-opacity=\"0\"/></linearGradient>"
      art += "<g clip-path=\"url(#oc)\"><rect width=\"1024\" height=\"1024\" fill=\"url(#sh)\"/></g>"
    }
    if lightNow > 0.005 {
      let streak = "id=\"streak\" transform=\"rotate(\(f(level(edge(spotNow).angle + tilt))))"
      top += "<g opacity=\"\(f(min(1, lightNow)))\"><g transform=\"\(place(spotNow, scale: size * max(1, lightNow), size: size, tilt: tilt))\">"
        + main(light).replacingOccurrences(of: "id=\"streak\" transform=\"rotate\\([-0-9.]+\\)", with: streak, options: .regularExpression) + "</g></g>"
    }
    if moves.contains(.twinkle) {
      for (i, at) in [0.07, 0.62, 0.3, 0.85].enumerated() {
        let q = (p + Double(i) * 0.25).truncatingRemainder(dividingBy: 1), k = q < 0.34 ? sin(.pi * q / 0.34) : 0
        if k > 0.02 { top += "<g transform=\"\(place(at, scale: size * (0.35 + 0.65 * k), size: size, tilt: tilt))\" opacity=\"\(f(k))\"><path d=\"\(ISAIconArt.star(130))\" fill=\"#fff\"/><circle r=\"15\" fill=\"#fff\"/></g>" }
      }
    }
    let (cx, cy) = (outline[0], outline[1])
    let move = "translate(\(f(cx)),\(f(cy))) rotate(\(f(tilt))) scale(\(f(size))) translate(\(f(-cx)),\(f(-cy)))"
    let file = { (t: String) in "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 1024 1024\" width=\"1024\" height=\"1024\"><defs>\(defs)</defs>\(t)</svg>" }
    let moved = { (t: String) in "<g transform=\"\(move)\">\(t)</g>" }
    return Layers(back: file("<rect width=\"1024\" height=\"1024\" fill=\"url(#bg)\"/>"), glow: halo.map { file(moved($0)) },
                  veil: halo == nil || veil.isEmpty ? nil : file(moved(veil)), front: file(moved(art) + top))
  }

  private func f(_ v: Double) -> String { String(format: "%.3f", v) }

  static func star(_ r: Double) -> String {
    let k = r * 0.035
    return "M0,\(-r)C\(k),\(-k) \(k),\(-k) \(r),0C\(k),\(k) \(k),\(k) 0,\(r)C\(-k),\(k) \(-k),\(k) \(-r),0C\(-k),\(-k) \(-k),\(-k) 0,\(-r)Z"
  }

  /// The place t on the edge, for things drawn over the shape: it goes with the size and tilt of the shape, but what is drawn there isn't
  /// turned. macOS draws a round gradient that is turned with a hard edge.
  private func place(_ t: Double, scale: Double, size: Double, tilt: Double) -> String {
    let e = edge(t), (dx, dy) = ((e.x - outline[0]) * size, (e.y - outline[1]) * size), a = tilt * .pi / 180
    return "translate(\(f(outline[0] + dx * cos(a) - dy * sin(a))),\(f(outline[1] + dx * sin(a) + dy * cos(a)))) scale(\(f(scale)))"
  }

  /// A direction as -90…90°: the streak looks the same both ways round.
  private func level(_ angle: Double) -> Double {
    let a = (angle + 90).truncatingRemainder(dividingBy: 180)
    return (a < 0 ? a + 180 : a) - 90
  }

  /// The point t (0…1) round the shape, from its right corner over the top edge, and the direction there (`along` in make.py).
  private func edge(_ t: Double) -> (x: Double, y: Double, angle: Double) {
    let (cx, cy, r, cr) = (outline[0], outline[1], outline[2], outline[3]), h = r - 2 * cr, side = h * 3.0.squareRoot(), arc = cr * 2 * .pi / 3
    var s = (t - floor(t)) * 3 * (side + arc) + arc / 2
    let n = Int(s / (side + arc))
    s -= Double(n) * (side + arc)
    let a = [0.0, 240, 120][n % 3], rad = { (d: Double) in d * .pi / 180 }
    let corner = { (d: Double) in (x: cx + h * cos(rad(d)), y: cy + h * sin(rad(d))) }
    let p = corner(a)
    if s < arc {
      let q = a + 60 - s / cr * 180 / .pi
      return (p.x + cr * cos(rad(q)), p.y + cr * sin(rad(q)), q - 90)
    }
    let q = a - 60, e = corner(a - 120), k = (s - arc) / side
    return (p.x + (e.x - p.x) * k + cr * cos(rad(q)), p.y + (e.y - p.y) * k + cr * sin(rad(q)), q - 90)
  }
}

/// Turns the colours of a piece of SVG text round the wheel at the same lightness (OKLCH), so yellow becomes a blue just as light.
enum ISAIconColour {
  private static let find = try! NSRegularExpression(pattern: "\"#([0-9a-fA-F]{6}|[0-9a-fA-F]{3})\"")

  static func turn(_ text: String, hue: Double, vivid: Double, bright: Double) -> String {
    if abs(hue.truncatingRemainder(dividingBy: 360)) < 0.01, abs(vivid - 1) < 0.005, abs(bright) < 0.005 { return text }
    var out = "", at = text.startIndex
    for m in find.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
      guard let whole = Range(m.range, in: text), let hex = Range(m.range(at: 1), in: text) else { continue }
      out += text[at..<whole.lowerBound] + "\"" + turn(hex: String(text[hex]), hue: hue, vivid: vivid, bright: bright) + "\""
      at = whole.upperBound
    }
    return out + text[at...]
  }

  static func turn(hex: String, hue: Double, vivid: Double, bright: Double) -> String {
    let h = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), full = h.count == 3 ? h.map { "\($0)\($0)" }.joined() : h
    let v = Int(full, radix: 16) ?? 0
    let lin = [16, 8, 0].map { s -> Double in let c = Double((v >> s) & 255) / 255; return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
    let l = cbrt(0.4122214708 * lin[0] + 0.5363325363 * lin[1] + 0.0514459929 * lin[2])
    let m = cbrt(0.2119034982 * lin[0] + 0.6806995451 * lin[1] + 0.1073969566 * lin[2])
    let s = cbrt(0.0883024619 * lin[0] + 0.2817188376 * lin[1] + 0.6299787005 * lin[2])
    var light = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
    let a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s, b = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
    var chroma = (a * a + b * b).squareRoot() * vivid
    let angle = atan2(b, a) + hue * .pi / 180
    light = pow(max(0, min(1, light)), pow(2, -bright))   // black and white stay what they are
    // Too strong for the screen at this lightness: less colour, never another one.
    for _ in 0..<24 {
      let rgb = srgb(light, chroma * cos(angle), chroma * sin(angle))
      if rgb.allSatisfy({ $0 > -0.002 && $0 < 1.002 }) { break }
      chroma *= 0.94
    }
    let n = srgb(light, chroma * cos(angle), chroma * sin(angle)).map { c -> Int in
      let c = max(0, min(1, c))
      return Int(((c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055) * 255).rounded())
    }
    return String(format: "#%02x%02x%02x", n[0], n[1], n[2])
  }

  private static func srgb(_ light: Double, _ a: Double, _ b: Double) -> [Double] {
    let l = pow(light + 0.3963377774 * a + 0.2158037573 * b, 3), m = pow(light - 0.1055613458 * a - 0.0638541728 * b, 3), s = pow(light - 0.0894841775 * a - 1.2914855480 * b, 3)
    return [4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s, -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s, -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s]
  }
}
