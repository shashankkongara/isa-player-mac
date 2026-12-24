//
//  ISAThemeCanvas.swift
//  ISA Player
//
//  The drawn half of the character themes: sparks, embers, smoke puffs, chains, lightning, runes. Drawn with
//  Core Graphics into memory the GPU reads directly, in design units with y down; only the spots touched last
//  time are cleared. The shader lays the picture over its own fire, always behind the labels.
//

import Cocoa

/// A colour with values 0…1.
private typealias RGB = SIMD3<Double>

private func seeded(_ seed: Int) -> () -> Double {
  var a = Int32(truncatingIfNeeded: seed)
  return {
    a = a &+ 0x6D2B79F5
    func shift(_ v: Int32, _ n: UInt32) -> Int32 { Int32(bitPattern: UInt32(bitPattern: v) >> n) }
    var t = (a ^ shift(a, 15)) &* (1 | a)
    t = (t &+ ((t ^ shift(t, 7)) &* (61 | t))) ^ t
    return Double(UInt32(bitPattern: t ^ shift(t, 14))) / 4294967296
  }
}

final class ISAThemeCanvas {
  private let c: CGContext
  private let size: CGSize
  private let space = CGColorSpace(name: CGColorSpace.sRGB)!
  /// What was drawn, to be cleared the next time this memory is used.
  private var dirty: [CGRect] = []
  private var accent = RGB(0.24, 0.92, 0.51)
  private var pale: RGB { accent * 0.3 + 0.7 }

  /// `scale`: pixels per design unit.
  init?(memory: UnsafeMutableRawPointer, width: Int, height: Int, rowBytes: Int, scale: Double) {
    guard let ctx = CGContext(data: memory, width: width, height: height, bitsPerComponent: 8, bytesPerRow: rowBytes, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
    c = ctx
    size = CGSize(width: Double(width) / scale, height: Double(height) / scale)
    c.clear(CGRect(x: 0, y: 0, width: width, height: height))
    c.translateBy(x: 0, y: CGFloat(height))
    c.scaleBy(x: scale, y: -scale)
    c.setShouldAntialias(true)
    c.setLineCap(.round)
    c.setLineJoin(.round)
  }

  // MARK: Small tools

  private func colour(_ v: RGB, _ a: Double) -> CGColor { CGColor(colorSpace: space, components: [v.x, v.y, v.z, min(1, max(0, a))].map { CGFloat($0) })! }
  private func adding(_ on: Bool) { c.setBlendMode(on ? .plusLighter : .normal) }
  private func stroke(_ p: CGPath, _ v: RGB, _ a: Double, _ width: Double) {
    guard a > 0.002 else { return }
    c.addPath(p)
    c.setStrokeColor(colour(v, a))
    c.setLineWidth(width)
    c.strokePath()
  }
  private func line(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: x0, y: y0)); p.addLine(to: CGPoint(x: x1, y: y1))
    return p
  }
  private func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double) -> CGPath { CGPath(ellipseIn: CGRect(x: x - rx, y: y - ry, width: 2 * rx, height: 2 * ry), transform: nil) }
  /// Part of an ellipse from angle `a` to `b`.
  private func arc(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ a: Double, _ b: Double) -> CGPath {
    let p = CGMutablePath(), n = max(4, Int(abs(b - a) * 8))
    for i in 0...n {
      let t = a + (b - a) * Double(i) / Double(n), q = CGPoint(x: x + cos(t) * rx, y: y + sin(t) * ry)
      if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
    }
    return p
  }
  private func polyline(_ pts: [(Double, Double)]) -> CGPath {
    let p = CGMutablePath()
    p.addLines(between: pts.map { CGPoint(x: $0.0, y: $0.1) })
    return p
  }
  /// A soft disc: colour stops from `(fx, fy)` to radius `r` round `(x, y)`.
  private func disc(_ x: Double, _ y: Double, _ r: Double, from f: (Double, Double)? = nil, _ stops: [(Double, RGB, Double)]) {
    guard r > 0.1, let g = CGGradient(colorsSpace: space, colors: stops.map { colour($0.1, $0.2) } as CFArray, locations: stops.map { CGFloat($0.0) }) else { return }
    c.drawRadialGradient(g, startCenter: CGPoint(x: f?.0 ?? x, y: f?.1 ?? y), startRadius: 0, endCenter: CGPoint(x: x, y: y), endRadius: r, options: [])
  }

  private static let glyphPaths: [CGPath] = ISAThemeTables.glyphs.map { g in
    let p = CGMutablePath()
    func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
    p.move(to: pt(0, -1))
    if g.stem { p.addLine(to: pt(0, 1)) } else { p.addLine(to: pt(0.55, 0)); p.addLine(to: pt(0, 1)); p.addLine(to: pt(-0.55, 0)); p.closeSubpath() }
    for s in g.strokes { p.move(to: pt(s[0], s[1])); p.addLine(to: pt(s[2], s[3])) }
    return p
  }
  private func glyph(_ x: Double, _ y: Double, _ angle: Double, _ s: Double, _ i: Int) -> CGPath {
    var t = CGAffineTransform(translationX: x, y: y).rotated(by: angle + .pi / 2).scaledBy(x: s, y: s)
    return Self.glyphPaths[((i % 16) + 16) % 16].copy(using: &t) ?? CGMutablePath()
  }

  private func touched(_ r: CGRect) { dirty.append(r) }
  private func touched(_ x: Double, _ y: Double, _ r: Double) { touched(CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }

  // MARK: One picture

  /// Draws everything as it is now.
  func draw(_ e: ISAThemeEngine, ticks: [Double]) {
    c.setBlendMode(.copy)
    for r in dirty { c.clear(r.insetBy(dx: -2, dy: -2)) }
    dirty.removeAll(keepingCapacity: true)
    let G = e.fire, red = e.still
    accent = G ? RGB(60, 235, 130) / 255 : e.motes.c
    let doom = !G && !e.iron
    if doom { playRunes(e) }
    if let r = e.place(.seek) {
      chapters(r, ticks, e)
      if doom { rail(e, r) }
    }
    if !red { for k in ISAThemeKey.allCases where k.isButton { press(e, k) } }
    if !red { particles(e) }
    c.setBlendMode(.normal)
  }

  /// Chapters: small notches in the chain or rail.
  private func chapters(_ r: ISAThemePlace, _ ticks: [Double], _ e: ISAThemeEngine) {
    guard !ticks.isEmpty else { return }
    adding(false)
    for t in ticks where t > 0.002 && t < 0.998 {
      let x = r.x + r.w * t, passed = x <= (e.knob ?? 0)
      stroke(line(x, r.cy - 5, x, r.cy + 5), RGB(0, 0, 0), 0.75, 3.4)
      stroke(line(x, r.cy - 4, x, r.cy + 4), passed ? e.palette.at(0.75) : RGB(0.72, 0.7, 0.67), passed ? 0.95 : 0.7, 1.5)
      touched(x, r.cy, 8)
    }
  }

  /// Doom's play button: a ring of eighteen runes.
  private func playRunes(_ e: ISAThemeEngine) {
    guard let g = e.place(.play) else { return }
    let s = e.now[ISAThemeKey.play.index], cc = e.control(.play), n = 18, sc = g.r / 38
    let rot = -Double.pi / 2 + (e.still ? 0 : s.spin * 0.04), rest = e.options["runes"] * (cc.idle ? cc.idleL : 0)
    let surge = cc.fx == 0, speed = surge ? e.own(.play, 0) : 1, after = surge ? e.own(.play, 1) : 1
    for i in 0..<n {
      let a = rot + Double(i) / Double(n) * .pi * 2, x = g.cx + cos(a) * 25.6 * sc, y = g.cy + sin(a) * 25.6 * sc
      let since = e.still ? 1 : s.fT - Double(i) * 0.028 / speed
      var lit = s.fT >= 0 && since > 0 ? isaClamp(since / 0.07) * exp(-max(0, since - 0.45) / after) * min(cc.str, 1.5) * (0.5 + 0.5 * cc.glow) : 0
      lit = max(lit, s.h * 0.35, s.lit * 0.85, rest * 0.32 * (0.85 + 0.15 * sin(e.time * 0.7 + Double(i) * 0.9))) * min(2, 0.12 + 0.88 * cc.rheat)
      adding(false)
      stroke(glyph(x, y + 0.5, a, 2.3 * sc, i), RGB(210, 225, 218) / 255, 0.17, 0.8)
      let p = glyph(x, y, a, 2.3 * sc, i)
      stroke(p, .zero, 0.75, 1.1)
      if lit > 0.01 {
        adding(true)
        stroke(p, accent, 0.5 * lit, 3.6 * max(1, sc))
        stroke(p, pale, lit, 1.1)
      }
    }
    touched(g.cx, g.cy, 25.6 * sc + 8)
  }

  /// Doom's timeline: the landing sigil, or lightning along the rail.
  private func rail(_ e: ISAThemeEngine, _ r: ISAThemePlace) {
    let cc = e.control(.seek), sy = r.cy, kx = e.knob ?? r.x, red = e.still
    func flat(_ squash: Double, _ body: () -> Void) {
      c.saveGState(); c.translateBy(x: kx, y: sy); c.scaleBy(x: 1, y: squash); body(); c.restoreGState()
      touched(kx, sy, 80)
    }
    if let t = e.trail {
      let ta = t.t - (t.land ? 0.05 : 0.42)
      if cc.fx == 33, ta > -0.05, ta < 1.1 {
        let v = red ? 0.6 : isaClamp((ta + 0.05) / 0.08) * exp(-max(0, ta - 0.15) / 0.35) * min(cc.str, 1.6)
        flat(0.5) { sigil(0, 0, min(1.4, v * 1.25), red ? 0 : ta, (14 + 8 * isaClamp(ta / 0.25)) * e.own(.seek, 0), 10, 0.9, cc.glow * 1.2) }
        let f = red ? 0 : exp(-max(0, ta) / 0.09) * isaClamp((ta + 0.05) / 0.05) * min(cc.str, 1.6)
        if f > 0.01 { adding(true); disc(kx, sy, 16, [(0, pale, 0.9 * f), (0.4, accent, 0.35 * f), (1, accent, 0)]) }
      }
      if cc.fx == 34, t.t < 0.7, !red {
        let v = isaClamp(t.t / 0.05) * (1 - isaClamp((t.t - 0.35) / 0.35)) * min(cc.str, 1.6)
        bolt(t.vx0, sy, t.hx, sy, Int(e.clock * 20), v, e.own(.seek, 0), 10, cc.glow)
      }
    }
    guard !red, e.dragGlow > 0.02 else { return }
    let d = e.dragGlow, way = e.dragDir, fast = min(1, abs(e.speed) / 400)
    if cc.fx == 33 { flat(0.42) { sigil(0, 0, min(1.2, 0.85 * d * min(cc.str, 1.6)), e.clock * 1.4, 10 + 9 * e.own(.seek, 0), 10, 1.4, cc.glow) } }
    if cc.fx == 34 {
      let l = 60 + 150 * fast, seed = Int(e.clock * 18)
      bolt(kx - way * l, sy + sin(e.clock * 7) * 1.5, kx - way * 8, sy, seed, min(1.3, d * min(cc.str, 1.6)), e.own(.seek, 0), 7, cc.glow)
      if Int(e.clock * 9) % 2 == 1 { bolt(kx - way * 8, sy, kx - way * (20 + l * 0.5), sy - 7 - 6 * fast, seed + 5, d * 0.7, 0.4, 4, cc.glow) }
    }
  }

  /// A control's effects stay within its own outline and a small margin, and never reach the timeline.
  private func clip(_ e: ISAThemeEngine, _ k: ISAThemeKey) {
    guard let g = e.place(k) else { return }
    let m = e.iron ? (g.kind == 0 ? 9 : g.round ? 6 : 4) : g.margin
    let box = CGRect(x: g.x - m, y: g.y - m, width: g.w + 2 * m, height: g.h + 2 * m)
    if g.round { c.addEllipse(in: CGRect(x: g.cx - g.r - m, y: g.cy - g.r - m, width: 2 * (g.r + m), height: 2 * (g.r + m))) }
    else { let q = min(box.height / 2, g.corner + m); c.addPath(CGPath(roundedRect: box, cornerWidth: q, cornerHeight: q, transform: nil)) }
    c.clip()
    if let s = e.place(.seek), g.cy > s.cy { c.clip(to: CGRect(x: g.x - 200, y: s.cy + 8, width: g.w + 400, height: 2000)) }
    if !dirty.contains(box) { touched(box) }
  }

  private func press(_ e: ISAThemeEngine, _ k: ISAThemeKey) {
    let s = e.now[k.index]
    guard s.aT >= 0, let g = e.place(k), (e.fire ? [1, 18] : [1, 2, 20, 21, 24]).contains(s.act) else { return }
    let cc = e.control(k), a = s.aT
    c.saveGState()
    clip(e, k)
    c.setAlpha(min(1, cc.str * 1.3))
    if e.fire {
      if s.act == 1 { lash(e, k, g, s, cc) } else { chain(e, k, g, s, cc, spectral: false) }
    } else {
      switch s.act {
      case 1:
        let v = isaClamp(a / 0.06) * exp(-max(0, a - 0.2) / 0.45) * min(cc.str, 1.6), plate = g.kind == 0, x = g.round ? g.cx : g.icon ?? g.x + 24
        let base = g.kind == 1 ? 12 : g.kind == 2 ? 22 : plate ? min(13, g.h * 0.32) : 9
        let n = Int(e.own(k, 0).rounded())
        sigil(x, g.cy, v * (plate ? 1.35 : 1), a * e.own(k, 1), min(base * cc.reach, (g.round ? g.r : g.h / 2) + (plate ? 12 : 8) - 15), n, 1, cc.glow)
        if plate { sealBand(g, x, a, v, n, e.own(k, 1), cc) }
      case 2: blast(e, k, g, s, cc)
      case 20: lightning(e, k, g, s, cc)
      case 21: orbit(e, k, g, s, cc)
      default: chain(e, k, g, s, cc, spectral: true)
      }
    }
    c.restoreGState()
  }

  // MARK: Chains

  /// One forged link: a cast shadow, a shaded steel body, a glint; heat glows from inside, or green energy runs through dark iron.
  private func link(_ x: Double, _ y: Double, _ angle: Double, _ face: Bool, _ sz: Double, _ hot: Double, _ fade: Double, _ pal: ISAThemePalette, _ energy: Double?) {
    guard fade >= 0.01 else { return }
    c.saveGState()
    defer { c.restoreGState() }
    c.translateBy(x: x, y: y); c.rotate(by: angle); c.scaleBy(x: sz, y: sz)
    func shape(_ dx: Double, _ dy: Double) -> CGPath { face ? oval(dx, dy, 4, 2.35) : line(-4.2 + dx, dy, 4.2 + dx, dy) }
    adding(false)
    stroke(shape(0.9, 1.7), .zero, 0.32 * fade, face ? 3.4 : 3.6)
    stroke(shape(0.45, 0.9), .zero, 0.6 * fade, face ? 2.3 : 2.6)
    let cool = 1 - isaClamp(hot * 0.9)
    var tones: [RGB] = [RGB(120, 138, 132) / 255, RGB(40, 48, 45) / 255, RGB(8, 12, 10) / 255]
    if energy == nil {
      let h = pal.at(0.18 + 0.3 * hot) * (1 - cool)
      tones = [RGB(150, 144, 138) / 255 * cool + h, RGB(58, 53, 50) / 255 * cool + h * 0.55, RGB(20, 17, 16) / 255 * cool + h * 0.25]
    }
    if let g = CGGradient(colorsSpace: space, colors: tones.map { colour($0, fade) } as CFArray, locations: [0, 0.45, 1]) {
      c.saveGState()
      c.addPath(shape(0, 0)); c.setLineWidth(face ? 1.7 : 2.1); c.replacePathWithStrokedPath(); c.clip()
      c.drawLinearGradient(g, start: CGPoint(x: 0, y: -2.6), end: CGPoint(x: 0, y: 2.6), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
      c.restoreGState()
    }
    stroke(face ? arc(0, 0, 4, 2.35, .pi * 1.08, .pi * 1.62) : line(-3.4, -0.5, 3.4, -0.5), RGB(1, 0.973, 0.925), (energy != nil ? 0.35 : 0.55 * cool + 0.2) * fade, 0.5)
    adding(true)
    if let v = energy {
      if v > 0.01 {
        stroke(shape(0, 0), accent, 0.28 * v * fade, face ? 3.6 : 4)
        stroke(shape(0, 0), pale, 0.9 * v * fade, face ? 0.6 : 0.7)
      }
    } else if hot > 0.03 {
      let h = pal.at(0.24 + 0.36 * hot)
      stroke(shape(0, 0), h, min(1, 0.85 * hot) * fade, face ? 1.1 : 1.3)
      stroke(shape(0, 0), h, 0.16 * hot * fade, 4.6)
    }
  }

  /// A hot chain whips through along its welt and is gone.
  private func lash(_ e: ISAThemeEngine, _ k: ISAThemeKey, _ g: ISAThemePlace, _ s: ISAThemeEngine.Now, _ cc: ISAThemeControl) {
    let a = s.aT * e.own(k, 1), welt = e.own(k, 0), cell = g.flush, pal = e.ownPalette(k) ?? e.palette
    let head = isaClamp(a / (cell ? 0.24 : 0.18))
    var tail = cell ? isaClamp((a - 0.34) / 0.5) : isaClamp((a - 0.2) / 0.36)
    tail = tail * tail * (3 - 2 * tail)
    let front = 1 - pow(1 - head, 2), u0 = s.side > 0 ? 0.5 + (g.h / 2) / (2 * (g.w + g.h)) : 0
    func at(_ u: Double) -> (Double, Double, Double) {
      if cell { let o = g.outline(u0 + (s.side > 0 ? 1 : -1) * u * 0.98, -3.5); return (o.x, o.y, o.a + (s.side > 0 ? 0 : .pi)) }
      if g.round { let t = s.a0 + (s.dir != 0 ? s.dir : 1) * u * .pi * 2; return (g.cx + cos(t) * g.rt, g.cy + sin(t) * g.rt, t + .pi / 2) }
      func p(_ u: Double) -> (Double, Double) { (s.side > 0 ? g.x + g.w * u : g.x + g.w * (1 - u), g.cy + max(2, g.h / 2 - 13) * sin(u * .pi * 1.5 + 0.6)) }
      let q = p(u), r = p(u + 0.01)
      return (q.0, q.1, atan2(r.1 - q.1, r.0 - q.0))
    }
    let length = g.round ? .pi * 2 * g.rt : cell ? 2 * (g.w + g.h) - 14 : g.w * 1.1, n = max(1, Int(length / 6.5)), size = cell || g.kind == 1 ? 0.85 : 1
    for i in 0...n {
      let u = Double(i) / Double(n)
      if u > front || u < tail { continue }
      let p = at(u), fade = isaClamp((front - u) * 12) * isaClamp((u - tail) * 10 + 0.2)
      let off = g.kind == 0 ? sin(u * 14 - a * 40) * 2.2 * (1 - head) : 0
      link(p.0, p.1 + off, p.2, i % 2 == 0, size, min(1.4, isaClamp(1 - (front - u) * 2.2) * min(cc.str, 1.5) * welt), fade, pal, nil)
    }
  }

  /// A chain coils round the outline, bites, then lets go: steel cools to grey, the spectral iron dissolves.
  private func chain(_ e: ISAThemeEngine, _ k: ISAThemeKey, _ g: ISAThemePlace, _ s: ISAThemeEngine.Now, _ cc: ISAThemeControl, spectral: Bool) {
    let a = s.aT, wraps = e.own(k, 0), small = g.flush || g.kind == 1, pal = e.ownPalette(k) ?? e.palette
    let sz = e.own(k, 1) * min(1.15, 0.8 + 0.2 * cc.reach) * (small ? 0.78 : 1), way = (cc.mirror ? -1 : 1) * s.side
    let arrive = isaClamp(a / 0.38), front = 1 - pow(1 - arrive, 2), bite = a > 0.38 ? exp(-(a - 0.38) / 0.25) : 0, off = isaClamp((a - 0.95) / 0.45), hold = 1 - off * off
    guard hold > 0.01 else { return }
    let m0 = 2.6 * sz + 1.6 * (1 - arrive) - 0.9 * bite + 1.5 * off, around = g.round ? .pi * 2 * (g.r + m0) : 2 * (g.w + g.h)
    let n = max(10, Int(around * wraps / (6.6 * sz))), crawl = way * (a * 0.05 + 0.04 * arrive), u0 = s.side > 0 ? 0 : 0.5, str = min(cc.str, 1.5)
    for i in 0...n {
      let u = Double(i) / Double(n) * wraps
      if u / wraps > front { break }
      let coil = floor(u), p = g.outline(u0 + way * u + crawl, min(g.margin - 2.5 * sz, m0 + coil * 2 * sz)), lead = isaClamp((front * wraps - u) * 3), odd = Double(i)
      let hot = spectral ? 0 : max(0, min(0.8, (0.04 + 0.7 * bite * bite + 0.7 * (1 - lead) * arrive) * str * (1 - off * 1.2) * (1 - 0.25 * coil)))
      let energy = (0.55 + 0.45 * bite) * (0.55 + 0.45 * sin(u * 18 - a * 14)) * str * (1 - off)
      let fade = hold * (spectral ? 1 - isaClamp(off * 1.6 - Double(i % 3) * 0.1) : 1) * isaClamp(lead * 2 + 0.4)
      link(p.x, p.y + off * off * 3 * (0.6 + 0.4 * sin(odd * 1.7)), p.a + (way < 0 ? .pi : 0) + off * 0.4 * sin(odd), i % 2 == 0, sz * (i % 2 == 0 ? 1.06 : 0.92), hot, fade, pal, spectral ? energy : nil)
    }
  }

  // MARK: Runes and lightning

  private func sigil(_ x: Double, _ y: Double, _ v: Double, _ t: Double, _ r0: Double, _ n: Int, _ spin: Double, _ glow: Double) {
    guard v >= 0.01 else { return }
    adding(true)
    let r = max(1, r0 + 6 * isaClamp(t / 0.5)), rot = t * 0.6 * spin, ring = oval(x, y, r, r)
    stroke(ring, accent, 0.22 * v * glow, 2.4)
    stroke(ring, pale, 0.55 * v, 0.7)
    for i in 0..<max(1, n) {
      let a = rot + Double(i) / Double(n) * .pi * 2, p = glyph(x + cos(a) * (r + 5.5), y + sin(a) * (r + 5.5), a, 2.3, i * 7 + 2)
      stroke(p, accent, 0.3 * v * glow, 2)
      stroke(p, pale, 0.8 * v, 0.7)
    }
    disc(x, y, r * 1.4, [(0, pale, 0.3 * v * glow), (1, accent, 0)])
  }

  /// The seal's runes run out from the icon round the whole frame and light the rim as they pass.
  private func sealBand(_ g: ISAThemePlace, _ x: Double, _ t: Double, _ v: Double, _ n: Int, _ spin: Double, _ cc: ISAThemeControl) {
    guard v >= 0.01 else { return }
    let around = 2 * (g.w + g.h), count = max(10, Int((around / 15 * min(1.4, max(0.6, Double(n) / 8))).rounded())), cover = isaClamp(t / 0.32), u0 = isaClamp((x - g.x) / g.w) * g.w / around
    adding(true)
    let rim = polyline((0...64).map { let o = g.outline(Double($0) / 64, -1.2); return (o.x, o.y) })
    stroke(rim, accent, 0.5 * v * cc.glow * cover, 3)
    stroke(rim, pale, 0.7 * v * cover, 0.9)
    for i in 0..<count {
      let du = (Double(i) + 0.5) / Double(count), far = min(du, 1 - du) * 2
      if far > cover { continue }
      let o = g.outline(u0 + du + t * 0.03 * spin, -4.5), flare = exp(-max(0, cover - far) / 0.25), p = glyph(o.x, o.y, o.a - .pi / 2, 2.1, i * 5 + 3)
      stroke(p, accent, (0.35 + 0.5 * flare) * v * cc.glow, 2.2)
      stroke(p, pale, (0.6 + 0.4 * flare) * v, 0.8)
    }
  }

  /// A flare where the hand blast leaves the control.
  private func blast(_ e: ISAThemeEngine, _ k: ISAThemeKey, _ g: ISAThemePlace, _ s: ISAThemeEngine.Now, _ cc: ISAThemeControl) {
    let v = isaClamp(s.aT / 0.04) * exp(-s.aT / 0.32) * min(cc.str, 1.6)
    guard v >= 0.01 else { return }
    let cell = g.flush && g.w < 80, pan = cell && g.w > g.h * 1.2
    let x = g.cx - s.side * (g.round ? g.r * 0.75 : g.w / 2 - 7), y = g.cy + (g.round ? g.r * 0.15 : pan ? 2 : cell ? g.h * 0.04 : g.h * 0.3)
    let r = min(g.h * (pan ? 0.3 : cell ? 0.6 : 0.45), 16) * (0.7 + 0.3 * e.own(k, 0)) * min(1.3, cc.reach) * (0.6 + 0.4 * cc.glow)
    c.saveGState()
    if g.round { c.addPath(oval(g.cx, g.cy, g.r - 1, g.r - 1)) } else { c.addRect(CGRect(x: g.x + 1, y: g.y + 1, width: g.w - 2, height: g.h - 2)) }
    c.clip()
    adding(true)
    c.translateBy(x: x, y: y)
    c.scaleBy(x: 1, y: 0.45 * e.own(k, 1))
    disc(0, 0, r, [(0, pale, 0.85 * v), (0.3, accent, 0.35 * v), (1, accent, 0)])
    c.restoreGState()
  }

  /// A jagged bolt between two points; a new `seed` every 50 ms makes it crackle.
  private func bolt(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ seed: Int, _ v: Double, _ branch: Double, _ amp: Double, _ glow: Double) {
    guard v >= 0.01 else { return }
    let R = seeded(seed &* 7919 &+ 13)
    var pts = [(x0, y0), (x1, y1)]
    // A long bolt gets more kinks, not longer ones.
    let levels = min(8, max(5, Int((log2(hypot(x1 - x0, y1 - y0) / 6)).rounded(.up))))
    for level in 0..<levels {
      var next = [pts[0]]
      for i in 1..<pts.count {
        let a = pts[i - 1], b = pts[i], dx = b.0 - a.0, dy = b.1 - a.1, l = max(hypot(dx, dy), 1e-6), off = (R() - 0.5) * amp * pow(0.55, Double(max(0, level - (levels - 5)))) * 2 * (level < levels - 5 ? 0.5 : 1)
        next.append(((a.0 + b.0) / 2 - dy / l * off, (a.1 + b.1) / 2 + dx / l * off))
        next.append(b)
      }
      pts = next
    }
    adding(true)
    let p = polyline(pts)
    stroke(p, accent, 0.18 * v * glow, 7)
    stroke(p, accent, 0.5 * v, 2.4)
    stroke(p, pale, v, 0.9)
    for _ in 0..<max(0, Int((branch * 3).rounded())) {
      let i0 = 4 + Int(R() * Double(pts.count - 8)), a = pts[i0], b = pts[min(pts.count - 1, i0 + 4)], dx = b.0 - a.0, dy = b.1 - a.1, l = hypot(dx, dy)
      let angle = atan2(dy, dx) + (R() < 0.5 ? -1 : 1) * (0.4 + 0.5 * R()), length = min(30, l * (2 + 2 * R())) * branch
      var arm = [a]
      for j in 1...5 { let q = length * Double(j) / 5; arm.append((a.0 + cos(angle) * q + (R() - 0.5) * amp * 0.5, a.1 + sin(angle) * q + (R() - 0.5) * amp * 0.5)) }
      let path = polyline(arm)
      stroke(path, accent, 0.35 * v, 1.6)
      stroke(path, pale, 0.6 * v, 0.6)
      touched(path.boundingBox.insetBy(dx: -4, dy: -4))
    }
    touched(p.boundingBox.insetBy(dx: -6, dy: -6))
  }

  private func lightning(_ e: ISAThemeEngine, _ k: ISAThemeKey, _ g: ISAThemePlace, _ s: ISAThemeEngine.Now, _ cc: ISAThemeControl) {
    let a = s.aT, seed = Int(e.clock * 20), amp = min(8, 3 + g.h * 0.12) * min(1.3, cc.reach), branch = e.own(k, 1)
    let env = isaClamp(a / 0.03) * (1 - isaClamp((a - 0.55) / 0.45)) * min(cc.str, 1.6)
    for b in 0..<max(1, Int(e.own(k, 0).rounded())) {
      let R = seeded(b * 131 + (seed / 2) * 17), seen = R() > 0.2 ? 1.0 : 0.25, u1 = R(), u2 = u1 + 0.28 + 0.44 * R(), p = g.outline(u1, -1.5), q = g.outline(u2, -1.5)
      bolt(p.x, p.y, q.x, q.y, seed + b * 31, env * seen, branch * 0.6, amp, cc.glow)
    }
    let crawl = isaClamp(a / 0.05) * (1 - isaClamp((a - 0.35) / 0.3))
    if crawl > 0.01 {
      let u = a * 1.6 * s.side, p = g.outline(u, 0.5), q = g.outline(u + 0.12, 0.5)
      bolt(p.x, p.y, q.x, q.y, seed + 977, crawl * min(cc.str, 1.6), 0, 2.5, cc.glow)
    }
  }

  /// Glyphs ride an ellipse hugging the control, bright in front and dim behind, then draw inward and flash.
  private func orbit(_ e: ISAThemeEngine, _ k: ISAThemeKey, _ g: ISAThemePlace, _ s: ISAThemeEngine.Now, _ cc: ISAThemeControl) {
    let a = s.aT, n = max(1, Int(e.own(k, 0).rounded())), speed = e.own(k, 1), small = g.round || g.flush, way: Double = cc.mirror ? -1 : 1
    let rx0 = (g.round ? g.r : g.w / 2) + g.margin * 0.45, ry0 = (g.round ? g.r : g.h / 2) + g.margin * 0.45, draw = isaClamp((a - 1.05) / 0.3), sc = 1 - 0.8 * draw * draw
    let rx = rx0 * sc, ry = ry0 * sc, rot = way * a * 4 * speed, size = small ? 3.6 : 4.0
    let v = isaClamp(a / 0.15) * (1 - isaClamp((a - 1.3) / 0.15)) * min(cc.str, 1.6)
    guard v >= 0.01 else { return }
    adding(true)
    let track = oval(g.cx, g.cy, rx, ry)
    stroke(track, accent, (small ? 0.3 : 0.16) * v * cc.glow, 1.2)
    stroke(track, accent, (small ? 0.12 : 0.07) * v * cc.glow, 5)
    if small {
      for i in 0..<n {
        let t = rot + Double(i) / Double(n) * .pi * 2, p = arc(g.cx, g.cy, rx, ry, t, t - way * min(0.9, 0.25 * speed + 0.3))
        stroke(p, accent, 0.35 * v * cc.glow, 2.4)
        stroke(p, pale, 0.35 * v, 0.8)
      }
    }
    for i in 0..<n {
      let t = rot + Double(i) / Double(n) * .pi * 2, depth = 0.3 + 0.7 * (0.5 + 0.5 * sin(t))
      let p = glyph(g.cx + cos(t) * rx, g.cy + sin(t) * ry, t + .pi / 2, size * (0.75 + 0.25 * depth), i * 5 + 3)
      adding(false)
      stroke(p, .zero, 0.55 * v * depth, 3.4)
      adding(true)
      stroke(p, accent, 0.32 * v * depth * cc.glow, 2.6)
      stroke(p, pale, 1.1 * v * depth, 1.1)
    }
    if a > 1.25 { disc(g.cx, g.cy, max(rx0, ry0), [(0, pale, min(1, 0.6 * exp(-(a - 1.3) / 0.1) * min(cc.str, 1.6))), (1, accent, 0)]) }
  }

  // MARK: Particles

  /// A bright head on a fading trail, then a small ring where it ends.
  private func missile(_ o: ISAThemeParticle, _ u: Double, _ e: ISAThemeEngine) {
    let pal = o.pal ?? e.palette, col = pal.at(0.55), hi = pal.at(1.2), pop = ISAThemeParticle.pop, fade = u < pop ? 1 : 1 - (u - pop) / (1 - pop)
    adding(true)
    var box = CGRect(x: o.x - 6, y: o.y - 6, width: 12, height: 12)
    for i in o.path.indices.dropFirst() {
      let w = Double(i) / Double(o.path.count), a = o.path[i - 1], b = o.path[i], p = line(a.x, a.y, b.x, b.y)
      stroke(p, col, 0.8 * w * w * fade, 3.4 * o.big * w)
      stroke(p, hi, w * w * fade, 1.1 * o.big)
      box = box.union(p.boundingBox.insetBy(dx: -3, dy: -3))
    }
    if u < pop {
      disc(o.x, o.y, 4.6 * o.big, [(0, hi, 1), (0.3, hi, 0.8), (0.55, col, 0.55), (1, col, 0)])
      disc(o.x, o.y, 1.25 * o.big, [(0, RGB(1, 1, 1), 0.95), (0.8, RGB(1, 1, 1), 0.95), (1, RGB(1, 1, 1), 0)])
    } else {
      let f = (u - pop) / (1 - pop), r = (1.5 + 3.2 * f.squareRoot()) * o.big
      stroke(oval(o.x, o.y, r, r), hi, 0.95 * (1 - f), 1.2 * o.big)
      disc(o.x, o.y, r * 1.15, [(0, hi, 1 - f), (0.4, col, 0.5 * (1 - f)), (1, col, 0)])
    }
    touched(box)
  }

  private func particles(_ e: ISAThemeEngine) {
    let seek = e.place(.seek), limit = seek.map { $0.cy + 10 } ?? -1e9
    var current: ISAThemeKey?, clipped = false
    for o in e.particles {
      let u = max(0, o.age) / o.life
      if u >= 1 || o.age < 0 { continue }
      if o.k != current {
        if clipped { c.restoreGState() }
        clipped = o.k != nil
        if let k = o.k { c.saveGState(); clip(e, k) }
        current = o.k
      }
      switch o.g {
      case .haze, .darkSmoke, .smoke:
        let above = seek.map { s in o.k.flatMap { e.place($0) }.map { $0.cy < s.cy } ?? false } ?? false
        var fade = above ? 1 : isaClamp((o.y - o.s * 0.4 - limit) / 14)
        if o.g != .haze { fade = max(fade, isaClamp((o.y - limit + 60) / 30)) }
        let ain = min(1, o.age / 0.25), aout = pow(1 - u, 1.4), tone = o.pal.map { $0.c * (235.0 / 255) } ?? accent
        adding(false)
        switch o.g {
        case .haze: let a = ain * aout * 0.11 * fade; disc(o.x, o.y, o.s, [(0, tone * 0.5 + 0.157, a), (0.5, tone * 0.35 + 0.078, a * 0.5), (1, RGB(30, 60, 50) / 255, 0)])
        case .smoke: let a = ain * aout * 0.16 * fade; disc(o.x, o.y, o.s, [(0, RGB(70, 64, 60) / 255, a), (0.6, RGB(50, 46, 43) / 255, a * 0.45), (1, RGB(30, 28, 26) / 255, 0)])
        default:
          let a = ain * aout * 0.5 * fade
          disc(o.x, o.y, o.s, from: (o.x, o.y - o.s * 0.15), [(0, RGB(4, 10, 7) / 255, a), (0.35, RGB(8, 22, 15) / 255, a * 0.75), (0.7, tone * 0.2, a * 0.3), (1, RGB(16, 40, 30) / 255, 0)])
          let g = ain * aout * o.gl * 0.42 * fade * (0.35 + 0.65 * exp(-o.age / 0.5))
          if g > 0.004 { adding(true); disc(o.x + cos(o.ph) * o.s * 0.25, o.y + sin(o.ph) * o.s * 0.2, o.s * 0.7, [(0, tone, g), (0.5, tone * 0.6, g * 0.35), (1, RGB(10, 60, 40) / 255, 0)]) }
        }
        touched(o.x, o.y, o.s * 1.3)
      case .ash:
        adding(false)
        c.saveGState()
        c.translateBy(x: o.x, y: o.y); c.rotate(by: o.ph + o.age * 3)
        c.setFillColor(colour((o.ph > 4 ? RGB(150, 140, 132) : RGB(96, 90, 86)) / 255, min(1, o.age * 6) * (1 - u) * 0.75))
        c.fill(CGRect(x: -o.s, y: -o.s * 0.45, width: o.s * 2, height: o.s * 0.9))
        c.restoreGState()
        if o.age < 0.25 {
          let f = 1 - o.age / 0.25
          adding(true)
          c.setFillColor(colour((o.pal ?? e.palette).at(0.6 * f), 0.8 * f))
          c.fill(CGRect(x: o.x - o.s * 0.5, y: o.y - o.s * 0.3, width: o.s, height: o.s * 0.6))
        }
        touched(o.x, o.y, o.s * 1.5)
      case .missile: missile(o, u, e)
      case .flare:
        let a = min(1, o.t * 1.4) * min(1, (1 - u) * 3), hue = (o.pal ?? e.palette).at(o.t * 1.1), p = line(o.x, o.y, o.x - o.vx * o.l, o.y - o.vy * o.l)
        adding(true)
        stroke(p, hue, a * 0.25, o.s * 2.6)
        stroke(p, hue, a, o.s)
        touched(p.boundingBox.insetBy(dx: -o.s * 2, dy: -o.s * 2))
      case .spark, .ember, .mote:
        let mote = o.g == .mote, hue = (o.pal ?? (mote ? e.motes : e.palette)).at(o.t * (mote ? 0.95 : 1.05))
        var a = min(1, o.t * 1.5) * min(1, (1 - u) * 2.5) * min(1, o.age * (o.g == .spark ? 40 : 8))
        // Motes fade before they reach the timeline (not those of a control above it).
        if mote, !o.free, let s = seek, !(o.k.flatMap { e.place($0) }.map { $0.cy < s.cy } ?? false) { a *= isaClamp((o.y - s.y - s.h / 2 - 10) / 12) }
        if a > 0.003 {
          adding(true)
          let p = line(o.x, o.y, o.x - o.vx * o.l, o.y - o.vy * o.l)
          stroke(p, hue, a * 0.22, o.s * 2.6)
          stroke(p, hue, a, o.s)
          touched(p.boundingBox.insetBy(dx: -o.s * 2, dy: -o.s * 2))
        }
      }
    }
    if clipped { c.restoreGState() }
  }
}
