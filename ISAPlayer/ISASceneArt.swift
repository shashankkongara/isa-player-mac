//
//  ISASceneArt.swift
//  ISA Player
//
//  The start and end marks of a favorite scene on the seek bar. One design for the normal look, in the bar's own
//  colours, and one per character theme: a glowing blade (Ghost Rider), an iron plate with an engraved arrow (Doom),
//  a lacquered plate with a lit arrow (Iron Man).
//
//  A start mark: the head points right, at the exact time, with a post into the track; an end mark is its mirror
//  image. The heads stand outside the scene, so that the marks of a short scene don't cover each other.
//  A mark is smaller than the knob, so that it never dominates it (the user, 23 Dec 2026).
//  See them without building: python3 isa-build/tools/scenemarks.py <out.html>
//

import Cocoa

struct ISASceneArt: Equatable {
  enum Kind { case plain, fire, iron, armour }
  /// `head`: only a short piece of the post, the knob stands there. `post`: the head is left out, another mark is too close.
  enum Part: Hashable { case whole, head, post }

  var kind = Kind.plain
  var light = "7FE0FF", mid = "38A8FF", deep = "2F6BFF"
  /// The post of the normal mark and the fine edge around it.
  var post = "FFFFFF", halo = "000000"
  /// Iron Man's plate and its edge.
  var lacquer = "8E1418", trim = "C9A14A"

  /// The thin line that joins a start and an end, and the light a mark gives off as it lands.
  var line: NSColor {
    let l = ISABarPalette.hex(light) ?? .white, m = ISABarPalette.hex(mid) ?? .white
    return ISABarPalette.mix(l, m, halo == "FFFFFF" ? 1 : kind == .plain ? 0 : 0.4)
  }
  /// Dark behind the line on the film, bright on a light panel.
  var edge: NSColor { (ISABarPalette.hex(halo) ?? .black).withAlphaComponent(0.7) }

  /// Half the width of the knob, measured in the app, and how much higher a mark stands to clear it.
  var knob: CGFloat { switch kind { case .plain: 9; case .fire: 8.8; case .iron: 11; case .armour: 8.4 } }
  var lift: CGFloat { switch kind { case .iron: 1.8; default: 0 } }
  /// The heads are drawn larger than they show.
  private var headScale: CGFloat { switch kind { case .plain: 0.58; case .fire, .iron: 0.62; case .armour: 0.56 } }

  init() {}

  /// The normal look. `onLight`: on the light panel.
  init(_ p: ISABarPalette, onLight: Bool) {
    func h(_ c: NSColor) -> String { ISABarPalette.hexString(c) }
    (light, mid, deep) = (h(p.light), h(p.mid), h(p.deep))
    guard onLight else { return }
    (post, halo) = ("10141C", "FFFFFF")
    (light, mid) = (h(p.mid), h(p.deep))
    // A nearly white bar: its marks would not be seen on the panel.
    if ISABarPalette.luminance(p.deep) > 0.6 { (light, mid) = ("8C96A8", "566074") }
  }

  /// A character theme, in the colour chosen for its fire or light.
  init(_ o: ISAThemeOptions) {
    let c = ISABarPalette.hex(o.hex) ?? .white
    func h(_ c: NSColor) -> String { ISABarPalette.hexString(c) }
    let paler: CGFloat
    switch o.character.rawValue {
    case "gr": (kind, paler) = (.fire, 0.6)
    case "dd": (kind, paler) = (.iron, 0.7)
    default: (kind, paler) = (.armour, 0.85)
    }
    if o.character == .im { (lacquer, trim) = (o.lacquer, o.trim) }
    (light, mid, deep) = (h(ISABarPalette.mix(c, .white, paler)), h(c), h(ISABarPalette.mix(c, .black, 0.4)))
  }

  // MARK: Drawing

  /// The mark's picture in units (its own points): this size, with the exact time and the middle of the track at `origin`,
  /// counted from the top left corner of a start mark.
  static let size = CGSize(width: 16, height: 28)
  static let origin = CGPoint(x: 13, y: 22)

  private struct Key: Hashable { let svg: String; let end: Bool; let width: Int }
  private static var cache: [Key: CGImage] = [:]

  /// `scale`: pixels per unit.
  func image(_ part: Part, end: Bool, scale: CGFloat) -> CGImage? {
    let svg = self.svg(part), w = Int(ceil(Self.size.width * scale)), h = Int(ceil(Self.size.height * scale))
    let key = Key(svg: svg, end: end, width: w)
    if let i = Self.cache[key] { return i }
    if Self.cache.count > 60 { Self.cache.removeAll() }   // colours tried out on the wheel, window sizes
    guard w > 0, w < 2000, let picture = NSImage(data: Data(svg.utf8)),
          let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    if end { c.translateBy(x: CGFloat(w), y: 0); c.scaleBy(x: -1, y: 1) }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
    picture.draw(in: NSRect(x: 0, y: 0, width: Self.size.width * scale, height: Self.size.height * scale))
    NSGraphicsContext.restoreGraphicsState()
    let image = c.makeImage()
    Self.cache[key] = image
    return image
  }

  private func svg(_ part: Part) -> String {
    let (paints, rim, head, stem, stub): (String, String, String, String, String) = switch kind {
    case .plain: (Self.plainPaints, Self.plainRim, Self.plainHead, Self.plainPost, Self.plainStub)
    case .fire: (Self.firePaints, Self.fireRim, Self.fireHead, Self.firePost, Self.fireStub)
    case .iron: (Self.ironPaints, Self.ironRim, Self.ironHead, Self.ironPost, Self.ironStub)
    case .armour: (Self.armourPaints, Self.armourRim, Self.armourHead, Self.armourPost, Self.armourStub)
    }
    // The heads are drawn larger than they show: brought to size around their tips.
    func small(_ s: String) -> String { "<g transform=\"translate(0 \(-13.2 - lift)) scale(\(headScale)) translate(0 14.8)\">" + s + "</g>" }
    let body = switch part { case .whole: small(rim) + stem + small(head); case .head: small(rim) + stub + small(head); case .post: stem }
    var s = #"<svg xmlns="http://www.w3.org/2000/svg" width="160" height="280" viewBox="0 0 16 28"><defs>"# + paints
      + #"</defs><g transform="translate(13 22)">"# + body + "</g></svg>"
    func shade(_ hex: String, _ f: CGFloat, _ add: CGFloat = 0) -> String {
      guard let c = ISABarPalette.hex(hex)?.usingColorSpace(.sRGB) else { return hex }
      func m(_ v: CGFloat) -> CGFloat { min(1, v * f + add) }
      return ISABarPalette.hexString(NSColor(srgbRed: m(c.redComponent), green: m(c.greenComponent), blue: m(c.blueComponent), alpha: 1))
    }
    for (name, hex) in [("LIGHT", light), ("MID", mid), ("DEEP", deep), ("POST", post), ("HALO", halo), ("LACQUER", lacquer), ("GLOSS", shade(lacquer, 1.5, 0.06)),
                        ("SHADE", shade(lacquer, 0.5)), ("TRIM", trim), ("SHINE", shade(trim, 1.1, 0.12)), ("BRONZE", shade(trim, 0.6))] {
      s = s.replacingOccurrences(of: "\"\(name)\"", with: "\"#\(hex)\"")
    }
    return s
  }

  // MARK: Shapes (x 0: the exact time, y 0: the middle of the track, y down)

  private static let plainPaints = #"""
    <linearGradient id="n" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="LIGHT"/>
    <stop offset="1" stop-color="MID"/>
    </linearGradient>
    """#
  private static let plainRim = #"""
    <path d="M-11.8 -20L-1.9 -14.4 -11.8 -8.8 -8.9 -14.4Z" fill="#000" stroke="#000" stroke-width="4.4" stroke-linejoin="round" opacity=".66"/>
    """#
  private static let plainHead = #"""
    <path d="M-11.8 -20L-1.9 -14.4 -11.8 -8.8 -8.9 -14.4Z" fill="url(#n)" stroke="url(#n)" stroke-width="1.9" stroke-linejoin="round"/>
    """#
  private static let plainPost = #"""
    <path d="M0 -15.4V-2.2" stroke="HALO" stroke-opacity=".7" stroke-width="3" stroke-linecap="round"/>
    <path d="M0 -15.4V-2.2" stroke="POST" stroke-width="1.7" stroke-linecap="round"/>
    """#
  private static let plainStub = #"""
    <path d="M0 -15.4V-9.6" stroke="HALO" stroke-opacity=".7" stroke-width="3" stroke-linecap="round"/>
    <path d="M0 -15.4V-9.6" stroke="POST" stroke-width="1.7" stroke-linecap="round"/>
    """#
  private static let firePaints = #"""
    <linearGradient id="h" x1="0" y1="0" x2="1" y2="0">
    <stop offset="0" stop-color="#6A5D55"/>
    <stop offset="0.18" stop-color="DEEP"/>
    <stop offset="0.42" stop-color="MID"/>
    <stop offset="1" stop-color="LIGHT"/>
    </linearGradient>
    <linearGradient id="p" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="LIGHT"/>
    <stop offset="0.45" stop-color="MID"/>
    <stop offset="1" stop-color="MID"/>
    </linearGradient>
    """#
  private static let fireRim = #"""
    <path d="M1 -14.8C-4.4 -16.6 -9 -18.8 -13.4 -21.8C-12.4 -19.4 -11.9 -17.2 -11.9 -14.8C-11.9 -12.4 -12.4 -10.2 -13.4 -7.8C-9 -10.8 -4.4 -13 1 -14.8Z" fill="#000" stroke="#000" stroke-width="2.6" stroke-linejoin="round" opacity="0.72"/>
    """#
  private static let fireHead = #"""
    <path d="M1 -14.8C-4.4 -16.6 -9 -18.8 -13.4 -21.8C-12.4 -19.4 -11.9 -17.2 -11.9 -14.8C-11.9 -12.4 -12.4 -10.2 -13.4 -7.8C-9 -10.8 -4.4 -13 1 -14.8Z" fill="url(#h)"/>
    <path d="M-12.7 -20.9C-8.6 -18.3 -4.4 -16.4 .2 -14.9" fill="none" stroke="#FFF3DC" stroke-width="1" stroke-opacity=".9"/>
    <path d="M-12.7 -8.7C-8.6 -11.3 -4.4 -13.2 .2 -14.7" fill="none" stroke="#FFF3DC" stroke-width=".7" stroke-opacity=".55"/>
    """#
  private static let firePost = #"""
    <path d="M-.9 -13.2L.4 -13.4 1.05 -12 .8 -5.2 0 -2.6 -.8 -5.2Z" fill="#000" stroke="#000" stroke-width="1.5" stroke-linejoin="round" opacity=".66"/>
    <path d="M-.9 -13.2L.4 -13.4 1.05 -12 .8 -5.2 0 -2.6 -.8 -5.2Z" fill="url(#p)"/>
    """#
  private static let fireStub = #"""
    <path d="M-.9 -13.2L.4 -13.4 1.05 -12 1 -9.2H-.9Z" fill="#000" stroke="#000" stroke-width="1.5" stroke-linejoin="round" opacity=".66"/>
    <path d="M-.9 -13.2L.4 -13.4 1.05 -12 1 -9.2H-.9Z" fill="MID"/>
    """#
  private static let ironPaints = #"""
    <linearGradient id="i" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#B7C1BC"/>
    <stop offset="0.18" stop-color="#6A746F"/>
    <stop offset="1" stop-color="#2C332F"/>
    </linearGradient>
    <linearGradient id="p" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#7E8883"/>
    <stop offset="1" stop-color="#2A302D"/>
    </linearGradient>
    """#
  private static let ironRim = #"""
    <path d="M-14 -21H-10.4C-5.6 -20.5 -2 -18.2 .8 -14.8C-2 -11.4 -5.6 -9 -10.4 -8.4H-14Z" fill="#000" stroke="#000" stroke-width="2.6" stroke-linejoin="round" opacity=".66"/>
    """#
  private static let ironHead = #"""
    <path d="M-14 -21H-10.4C-5.6 -20.5 -2 -18.2 .8 -14.8C-2 -11.4 -5.6 -9 -10.4 -8.4H-14Z" fill="url(#i)"/>
    <path d="M-13.5 -20.5H-10.4C-5.9 -20 -2.6 -18 .1 -14.8C-2.6 -11.6 -5.9 -9.4 -10.4 -8.9H-13.5Z" fill="none" stroke="#D3DDD8" stroke-opacity=".85" stroke-width=".9"/>
    <path d="M-10.2 -18.8L-5.4 -14.8 -10.2 -10.8" fill="none" stroke="#040605" stroke-width="4.8"/>
    <path d="M-10.2 -18.8L-5.4 -14.8 -10.2 -10.8" fill="none" stroke="MID" stroke-width="3"/>
    <path d="M-10.2 -18.8L-5.4 -14.8 -10.2 -10.8" fill="none" stroke="LIGHT" stroke-width="1.5"/>
    """#
  private static let ironPost = #"""
    <path d="M-1.05 -15L.3 -15.3 1.05 -14V-1L0 .6 -1.05 -1Z" fill="#000" stroke="#000" stroke-width="1.5" stroke-linejoin="round" opacity=".66"/>
    <path d="M-1.05 -15L.3 -15.3 1.05 -14V-1L0 .6 -1.05 -1Z" fill="url(#p)"/>
    <path d="M0 -12.6V-1.2" stroke="MID" stroke-width=".8"/>
    """#
  private static let ironStub = #"""
    <path d="M-1.05 -15L.3 -15.3 1.05 -14V-11.2H-1.05Z" fill="#000" stroke="#000" stroke-width="1.5" stroke-linejoin="round" opacity=".66"/>
    <path d="M-1.05 -15L.3 -15.3 1.05 -14V-11.2H-1.05Z" fill="#7E8883"/>
    <path d="M0 -13.6V-11.2" stroke="MID" stroke-width=".8"/>
    """#
  private static let armourPaints = #"""
    <linearGradient id="l" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="GLOSS"/>
    <stop offset="0.5" stop-color="LACQUER"/>
    <stop offset="1" stop-color="SHADE"/>
    </linearGradient>
    <linearGradient id="t" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="SHINE"/>
    <stop offset="0.5" stop-color="TRIM"/>
    <stop offset="1" stop-color="BRONZE"/>
    </linearGradient>
    """#
  private static let armourRim = #"""
    <path d="M-14.6 -19.4L-12.4 -21.6H-8.6L1.4 -14.8 -8.6 -8H-12.4L-14.6 -10.2Z" fill="#000" stroke="#000" stroke-width="2" stroke-linejoin="round" opacity=".7"/>
    """#
  private static let armourHead = #"""
    <path d="M-14.6 -19.4L-12.4 -21.6H-8.6L1.4 -14.8 -8.6 -8H-12.4L-14.6 -10.2Z" fill="url(#t)"/>
    <path d="M-13.6 -19L-12 -20.6H-8.9L-.5 -14.8 -8.9 -9H-12L-13.6 -10.6Z" fill="url(#l)"/>
    <path d="M-12.1 -18.8L-3.7 -14.8 -12.1 -10.8Z" fill="#14090B" stroke="#14090B" stroke-width="1.6" stroke-linejoin="round"/>
    <path d="M-12.1 -18.8L-3.7 -14.8 -12.1 -10.8Z" fill="MID"/>
    <path d="M-11.1 -16.9L-6.4 -14.8 -11.1 -12.7Z" fill="LIGHT" stroke="LIGHT" stroke-width=".8" stroke-linejoin="round"/>
    """#
  private static let armourPost = #"""
    <path d="M-1.05 -13.2L.3 -13.5 1.05 -12.2V-5.1L.4 -3.9H-.4L-1.05 -5.1Z" fill="#000" stroke="#000" stroke-width="1.5" stroke-linejoin="round" opacity=".66"/>
    <path d="M-1.05 -13.2L.3 -13.5 1.05 -12.2V-5.1L.4 -3.9H-.4L-1.05 -5.1Z" fill="url(#t)"/>
    <path d="M0 -10.6V-5" stroke="LIGHT" stroke-width=".7"/>
    """#
  private static let armourStub = #"""
    <path d="M-1.05 -13.2L.3 -13.5 1.05 -12.2V-8.6H-1.05Z" fill="#000" stroke="#000" stroke-width="1.5" stroke-linejoin="round" opacity=".66"/>
    <path d="M-1.05 -13.2L.3 -13.5 1.05 -12.2V-8.6H-1.05Z" fill="TRIM"/>
    <path d="M0 -11.2V-8.6" stroke="LIGHT" stroke-width=".7"/>
    """#
}
