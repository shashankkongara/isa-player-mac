//
//  ISASceneArt.swift
//  ISA Player
//
//  The start and end marks of a favorite scene on the seek bar. One design for the normal look, in the bar's own
//  colours, and one per character theme: a barbed iron head with a glowing point (Ghost Rider), a riveted plate with
//  an engraved arrow (Doom), a lacquered plate with a small reactor (Iron Man).
//
//  A start mark: the head points right, at the exact time, with a post through the track; an end mark is its mirror
//  image. A mark is smaller than the knob (18 units), so that it never outshines it (the user, 23 Dec 2026). The heads stand outside the scene, so that the marks of a short scene don't cover each other.
//  See them without building: python3 isa-build/tools/scenemarks.py <out.html>
//

import Cocoa

struct ISASceneArt: Equatable {
  enum Kind { case plain, fire, iron, armour }
  /// `head`: the post is left out, the knob stands there. `post`: the head is left out, another mark is too close.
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
  var edge: NSColor { (ISABarPalette.hex(halo) ?? .black).withAlphaComponent(0.6) }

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
    (light, mid, deep) = (h(ISABarPalette.mix(c, .white, paler)), h(c), h(ISABarPalette.mix(c, .black, 0.4)))
  }

  // MARK: Drawing

  /// The mark's picture in units (its own points): this size, with the exact time and the middle of the track at `origin`,
  /// counted from the top left corner of a start mark.
  static let size = CGSize(width: 16, height: 27)
  static let origin = CGPoint(x: 13, y: 20)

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
    let (paints, rim, head, stem): (String, String, String, String) = switch kind {
    case .plain: (Self.plainPaints, Self.plainRim, Self.plainHead, Self.plainPost)
    case .fire: (Self.firePaints, Self.fireRim, Self.fireHead, Self.firePost)
    case .iron: (Self.ironPaints, Self.ironRim, Self.ironHead, Self.ironPost)
    case .armour: (Self.armourPaints, Self.armourRim, Self.armourHead, Self.armourPost)
    }
    func small(_ s: String) -> String { Self.headPlace + s + "</g>" }
    let body = switch part { case .whole: small(rim) + stem + small(head); case .head: small(rim) + small(head); case .post: stem }
    var s = #"<svg xmlns="http://www.w3.org/2000/svg" width="160" height="270" viewBox="0 0 16 27"><defs>"# + paints
      + #"</defs><g transform="translate(13 20)">"# + body + "</g></svg>"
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

  /// The heads below are drawn larger than they show: brought to size here, around their tips.
  private static let headPlace = #"<g transform="translate(0 -13.2) scale(.68) translate(0 14.8)">"#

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
    <path d="M0 -16.4V4.4" stroke="HALO" stroke-opacity=".6" stroke-width="2.9" stroke-linecap="round"/>
    <path d="M0 -16.4V4.4" stroke="POST" stroke-width="1.7" stroke-linecap="round"/>
    """#
  private static let firePaints = #"""
    <linearGradient id="s" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#E6E1DA"/>
    <stop offset="0.4" stop-color="#938D87"/>
    <stop offset="1" stop-color="#4E4844"/>
    </linearGradient>
    <linearGradient id="h" x1="0" y1="0" x2="1" y2="0">
    <stop offset="0" stop-color="DEEP" stop-opacity="0"/>
    <stop offset="0.4" stop-color="DEEP" stop-opacity="0.12"/>
    <stop offset="0.68" stop-color="MID" stop-opacity="0.95"/>
    <stop offset="1" stop-color="LIGHT"/>
    </linearGradient>
    <linearGradient id="p" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#B8B2AB"/>
    <stop offset="0.45" stop-color="#5A5551"/>
    <stop offset="1" stop-color="MID"/>
    </linearGradient>
    """#
  private static let fireRim = #"""
    <path d="M1 -14.6C-3.4 -16.2 -7 -18.6 -10.4 -23C-10.6 -20.4 -11.6 -18.6 -14.6 -17.6C-11.6 -16.8 -10.2 -15.9 -10 -14.4C-10.2 -12.8 -11.4 -11.8 -14 -11.2C-11.4 -10.4 -10.2 -9.6 -9.8 -7.6C-6.8 -10.6 -3.4 -13 1 -14.6Z" fill="#000" stroke="#000" stroke-width="2.6" stroke-linejoin="round" opacity=".66"/>
    """#
  private static let fireHead = #"""
    <path d="M1 -14.6C-3.4 -16.2 -7 -18.6 -10.4 -23C-10.6 -20.4 -11.6 -18.6 -14.6 -17.6C-11.6 -16.8 -10.2 -15.9 -10 -14.4C-10.2 -12.8 -11.4 -11.8 -14 -11.2C-11.4 -10.4 -10.2 -9.6 -9.8 -7.6C-6.8 -10.6 -3.4 -13 1 -14.6Z" fill="url(#s)"/>
    <path d="M1 -14.6C-3.4 -16.2 -7 -18.6 -10.4 -23C-10.6 -20.4 -11.6 -18.6 -14.6 -17.6C-11.6 -16.8 -10.2 -15.9 -10 -14.4C-10.2 -12.8 -11.4 -11.8 -14 -11.2C-11.4 -10.4 -10.2 -9.6 -9.8 -7.6C-6.8 -10.6 -3.4 -13 1 -14.6Z" fill="url(#h)"/>
    <path d="M-10 -21.4C-7 -18 -3.6 -15.9 .4 -14.7" fill="none" stroke="#FFF3DC" stroke-width=".9" stroke-opacity=".8"/>
    <path d="M-9.7 -8.6C-6.8 -11.3 -3.6 -13.3 -.4 -14.4" fill="none" stroke="LIGHT" stroke-width=".8" stroke-opacity=".5"/>
    """#
  private static let firePost = #"""
    <path d="M-.9 -13.1L.4 -13.3 1.05 -12 .8 -2.6 0 .6 -.8 -2.6Z" fill="#000" stroke="#000" stroke-width="1.5" stroke-linejoin="round" opacity=".66"/>
    <path d="M-.9 -13.1L.4 -13.3 1.05 -12 .8 -2.6 0 .6 -.8 -2.6Z" fill="url(#p)"/>
    """#
  private static let ironPaints = #"""
    <linearGradient id="i" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#A5AFAA"/>
    <stop offset="0.18" stop-color="#5B645F"/>
    <stop offset="1" stop-color="#1B201D"/>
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
    <path d="M-13.4 -20.5H-10.4C-6 -20 -2.8 -18 -.2 -15.1" fill="none" stroke="#E4EBE7" stroke-opacity=".75" stroke-width=".8"/>
    <path d="M-8.3 -18.2L-4.8 -14.8 -8.3 -11.4" fill="none" stroke="#040605" stroke-width="4"/>
    <path d="M-8.3 -18.2L-4.8 -14.8 -8.3 -11.4" fill="none" stroke="MID" stroke-width="2.4"/>
    <path d="M-8.3 -18.2L-4.8 -14.8 -8.3 -11.4" fill="none" stroke="LIGHT" stroke-width="1"/>
    <circle cx="-11.9" cy="-18.6" r=".9" fill="#0A0D0B"/>
    <circle cx="-11.9" cy="-11" r=".9" fill="#0A0D0B"/>
    <circle cx="-11.9" cy="-18.4" r=".5" fill="#AEB8B3"/>
    <circle cx="-11.9" cy="-10.8" r=".5" fill="#AEB8B3"/>
    """#
  private static let ironPost = #"""
    <path d="M-1.05 -13.2L.3 -13.5 1.05 -12.2V-1L0 .6 -1.05 -1Z" fill="#000" stroke="#000" stroke-width="1.5" stroke-linejoin="round" opacity=".66"/>
    <path d="M-1.05 -13.2L.3 -13.5 1.05 -12.2V-1L0 .6 -1.05 -1Z" fill="url(#p)"/>
    <path d="M0 -10.8V-1.2" stroke="MID" stroke-width=".8"/>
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
    <path d="M-14.6 -19.4L-12.4 -21.6H-8L.8 -14.8 -8 -8H-12.4L-14.6 -10.2Z" fill="#000" stroke="#000" stroke-width="2.6" stroke-linejoin="round" opacity=".66"/>
    """#
  private static let armourHead = #"""
    <path d="M-14.6 -19.4L-12.4 -21.6H-8L.8 -14.8 -8 -8H-12.4L-14.6 -10.2Z" fill="url(#t)"/>
    <path d="M-13.1 -18.8L-11.8 -20.1H-8.5L-1.7 -14.8 -8.5 -9.5H-11.8L-13.1 -10.8Z" fill="url(#l)"/>
    <path d="M-12.2 -18.6L-11.4 -19.3H-8.8L-5 -16.4" fill="none" stroke="#fff" stroke-opacity=".6" stroke-width=".8"/>
    <circle cx="-8" cy="-14.8" r="3" fill="#14090B"/>
    <circle cx="-8" cy="-14.8" r="2.3" fill="MID"/>
    <circle cx="-8" cy="-14.8" r="1.2" fill="LIGHT"/>
    """#
  private static let armourPost = #"""
    <path d="M-1.05 -13.2L.3 -13.5 1.05 -12.2V-.6L.4 .6H-.4L-1.05 -.6Z" fill="#000" stroke="#000" stroke-width="1.5" stroke-linejoin="round" opacity=".66"/>
    <path d="M-1.05 -13.2L.3 -13.5 1.05 -12.2V-.6L.4 .6H-.4L-1.05 -.6Z" fill="url(#t)"/>
    <path d="M0 -10.6V-.8" stroke="LIGHT" stroke-width=".7"/>
    """#
}
