//
//  ISAThemeEngine.swift
//  ISA Player
//
//  Moves the character themes: what each control is doing (hover, press, its effect's time), the sparks,
//  embers and smoke puffs, the light travelling along the timeline, and the numbers the shader needs.
//  All lengths are design units with y running down; ISAThemeView converts and draws.
//

import Cocoa

func isaClamp(_ x: Double) -> Double { min(1, max(0, x)) }
func isaEaseOut(_ x: Double) -> Double { 1 - pow(1 - isaClamp(x), 3) }
func isaEaseInOut(_ x: Double) -> Double { let x = isaClamp(x); return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2 }
private func rnd(_ a: Double, _ b: Double) -> Double { Double.random(in: a..<b) }
private func any() -> Double { Double.random(in: 0..<1) }
private func approach(_ v: Double, _ t: Double, _ dt: Double, _ up: Double, _ down: Double) -> Double { v + (t - v) * (1 - exp(-dt / (t > v ? up : down))) }

/// Where a control is and what it is made of.
struct ISAThemePlace: Equatable {
  /// 0 plate, 1 ring, 2 play disc, 3 cell inside a container, 4 timeline, 5 volume slider.
  var kind: Int
  var x: Double, y: Double, w: Double, h: Double
  var corner = 11.0
  /// Centre of the icon, where a rune seal opens.
  var icon: Double?
  /// Box round the icon and its text (left, top, right, bottom): light behind it is held back.
  var label: SIMD4<Double>?

  var cx: Double { x + w / 2 }
  var cy: Double { y + h / 2 }
  var round: Bool { kind == 1 || kind == 2 }
  var flush: Bool { kind == 3 }
  /// Radius of a round control; half the height of a box.
  var r: Double { kind == 1 ? w / 2 - 3.5 : kind == 2 ? w / 2 : min(w, h) / 2 }
  /// Radius of the ring that heats up.
  var rt: Double { r * (kind == 1 ? 0.87 : 0.88) }
  var rad: Double { round ? r : corner }
  /// How far effects may reach beyond the control.
  var margin: Double { kind == 0 ? 12 : 8 }

  /// Point on the outline, `u` 0…1 clockwise from the top left, `m` further out: x, y and direction.
  func outline(_ u: Double, _ m: Double) -> (x: Double, y: Double, a: Double) {
    let u = u - floor(u)
    if round {
      let q = r + m, a = -Double.pi / 2 + u * .pi * 2
      return (cx + cos(a) * q, cy + sin(a) * q, a + .pi / 2)
    }
    let rr = min(rad + m, h / 2 + m), x0 = x - m, y0 = y - m, w = self.w + 2 * m, h = self.h + 2 * m
    let sw = w - 2 * rr, sh = h - 2 * rr, arc = Double.pi * rr / 2
    var d = u * (2 * sw + 2 * sh + 4 * arc)
    let parts: [(Double, Bool, Double, Double, Double)] = [
      (sw, true, x0 + rr, y0, 0), (arc, false, x0 + w - rr, y0 + rr, -.pi / 2), (sh, true, x0 + w, y0 + rr, .pi / 2), (arc, false, x0 + w - rr, y0 + h - rr, 0),
      (sw, true, x0 + w - rr, y0 + h, .pi), (arc, false, x0 + rr, y0 + h - rr, .pi / 2), (sh, true, x0, y0 + h - rr, -.pi / 2), (arc, false, x0 + rr, y0 + rr, .pi)]
    for (i, p) in parts.enumerated() {
      if d <= p.0 || i == 7 {
        if p.1 { return (p.2 + cos(p.4) * d, p.3 + sin(p.4) * d, p.4) }
        let a = p.4 + d / max(rr, 0.01)
        return (p.2 + cos(a) * rr, p.3 + sin(a) * rr, a + .pi / 2)
      }
      d -= p.0
    }
    return (x, y, 0)
  }
}

struct ISAThemeBox: Equatable { var x: Double, y: Double, w: Double, h: Double, corner: Double }

struct ISAThemeParticle {
  enum Kind { case ember, mote, spark, haze, ash, darkSmoke, smoke, missile, flare }
  var g: Kind
  var x: Double, y: Double, vx: Double, vy: Double
  /// Heat, age (negative: waits), life, size, phase, streak length.
  var t = 1.0, age = 0.0, life = 1.0, s = 1.0, ph = 0.0, l = 0.02
  var drag: Double?
  var floor: Double?
  /// Green light inside dark smoke.
  var gl = 0.0
  var free = false
  /// Speed of its clock.
  var ts = 1.0
  var pal: ISAThemePalette?
  /// Clipped to this control.
  var k: ISAThemeKey?
  /// A missile: how much it turns, its size, the sparks it ends in, where it has been.
  var turn = 0.0, big = 1.0, pops = 0, flush = false, path: [SIMD2<Double>] = []
  static let pop = 0.84
}

final class ISAThemeEngine {
  /// What one control is doing.
  struct Now {
    var h = 0.0, ff = 0.0, fT = -1.0, fEl = 0.0, cT = 0.0, ix = 0.0, iy = 0.0, bp = 0.0, ch = 0.0, press = 0.0, spin = 0.0, spinV = 0.0
    var gp = 0.0, gI = 0.0, a0 = 0.0, dir = 0.0, sw = 1.0, on = 0.0, act = 0, aT = -1.0, el = 0.0, side = 1.0, lit = 0.0
    var cd: (Double, Double, Double, Double)?
    var win = 1.0, life = 1.0, rm = 0.3
    /// Heat of the label, 0…1, and how far a hammer blow pushes it down.
    var heat = 0.0, dip = 0.0
    /// Extra dark behind the label while light passes under it.
    var shade = 0.0
    var tint: SIMD3<Double>?
  }
  struct Trail { var x0: Double, x1: Double, vx0: Double, t = 0.0, i = 1.0, hx: Double, land = false }

  var options: ISAThemeOptions { didSet { if options.character != oldValue.character { reset() }; colours() } }
  var still = false { didSet { if still != oldValue { reset() } } }
  private(set) var palette = ISAThemePalette.fires[0]
  /// Doom's motes are a little paler than its light.
  private(set) var motes = ISAThemePalette.doom

  private(set) var places: [ISAThemePlace?] = Array(repeating: nil, count: ISAThemeKey.allCases.count)
  private(set) var boxes: [ISAThemeBox] = []
  private(set) var now: [Now] = Array(repeating: Now(), count: ISAThemeKey.allCases.count)
  var particles: [ISAThemeParticle] = []

  // What the bar tells.
  var pointer: (x: Double, y: Double)?
  var hovered: ISAThemeKey?
  var pressed: ISAThemeKey?
  /// Lit as if the mouse were on them: their panel is open, or the feature is on.
  var held: Set<ISAThemeKey> = []
  var filled = false
  var muted = false
  /// 0…1
  private(set) var position = 0.0
  private(set) var volume = 0.7
  var draggingSeek = false
  var draggingVolume = false

  /// Iron Man's reactor: running or paused, how far it has powered up, its surge, how far the light has run round the coils.
  var playing = true { didSet { if bound?.to == playing { bound = nil } } }
  private var bound: (to: Bool, until: Double)?
  private(set) var power = 1.0, surge = 0.0, chase = 0.0
  var runs: Bool { bound?.to ?? playing }
  /// Play was clicked: the reactor answers at once, before the player has.
  func turns() { bound = (!playing, clock + 0.8) }

  // Timeline.
  private(set) var knob: Double?
  private(set) var speed = 0.0, seekHover = 0.0, wheel = 0.0
  private(set) var trail: Trail?
  private(set) var dragGlow = 0.0, dragDir = 1.0
  private var volumeMove = 0.0, volumeHold = 0.0
  private(set) var time = 0.0, clock = 0.0
  private var queue: [(k: ISAThemeKey, at: Double)] = []

  init(_ o: ISAThemeOptions) { options = o; colours() }

  /// A copy of this moment, drawn away from the main thread while this one moves on.
  init(copy e: ISAThemeEngine) {
    options = e.options; still = e.still; palette = e.palette; motes = e.motes
    places = e.places; boxes = e.boxes; now = e.now; particles = e.particles
    pointer = e.pointer; hovered = e.hovered; pressed = e.pressed; held = e.held; filled = e.filled; muted = e.muted
    position = e.position; volume = e.volume; draggingSeek = e.draggingSeek; draggingVolume = e.draggingVolume
    knob = e.knob; speed = e.speed; seekHover = e.seekHover; wheel = e.wheel; trail = e.trail; dragGlow = e.dragGlow; dragDir = e.dragDir
    volumeMove = e.volumeMove; volumeHold = e.volumeHold; time = e.time; clock = e.clock
    playing = e.playing; bound = e.bound; power = e.power; surge = e.surge; chase = e.chase
  }

  private func colours() {
    palette = .theme(options)
    motes = palette
    if palette == .doom { motes = ISAThemePalette(e: [4, 2, 2.7], w: [0.5, 1, 0.66], s: 6.5, c: ISAThemePalette.doom.c) }
  }

  var fire: Bool { options.character == .gr }
  var iron: Bool { options.character == .im }
  func control(_ k: ISAThemeKey) -> ISAThemeControl { options.control(k) }
  func place(_ k: ISAThemeKey) -> ISAThemePlace? { places[k.index] }
  func own(_ k: ISAThemeKey, _ i: Int) -> Double { let c = control(k); return c.own(options.character.effect(k, c.fx), i) }
  func ownPalette(_ k: ISAThemeKey) -> ISAThemePalette? { let c = control(k); return c.colOn ? .of(c.col) : nil }

  func reset() {
    particles = []; trail = nil; queue = []; knob = nil; speed = 0
    now = Array(repeating: Now(), count: ISAThemeKey.allCases.count)
  }

  func set(places p: [ISAThemePlace?], boxes b: [ISAThemeBox]) {
    // The timeline moved or changed length (a longer time beside it, a new window size): what runs along it goes on.
    if let a = places[ISAThemeKey.seek.index], let b = p[ISAThemeKey.seek.index], a.w > 1 {
      if a != b {
        func moved(_ x: Double) -> Double { b.x + (x - a.x) / a.w * b.w }
        knob = knob.map(moved)
        if var t = trail { t.x0 = moved(t.x0); t.x1 = moved(t.x1); t.vx0 = moved(t.vx0); t.hx = moved(t.hx); trail = t }
      }
    } else { knob = nil; trail = nil }
    places = p
    boxes = b
  }

  /// Nothing moves except what always does (idle fire and smoke): the view may draw at half the rate.
  var calm: Bool {
    trail == nil && queue.isEmpty && !draggingSeek && !draggingVolume && dragGlow < 0.02 && pressed == nil
      && now.allSatisfy { $0.aT < 0 && $0.fT < 0 && ($0.h < 0.01 || $0.h > 0.97) && $0.press < 0.01 } && (!iron || abs(power - (runs ? 1 : 0)) < 0.01)
  }
  /// Nothing moves at all.
  var quiet: Bool { calm && particles.isEmpty && (still || options["idle"] == 0) }

  // MARK: Input

  func set(position p: Double, jumps: Bool = true) {
    guard p.isFinite, abs(p - position) > 1e-9 else { return }
    let old = position
    position = p
    if draggingSeek, let r = place(.seek), abs(p - dragFrom) * r.w > 4 { dragged = true }
    guard jumps, !draggingSeek, let r = place(.seek) else { return }
    // Playing on moves it evenly (fast on a short film); anything more is a jump.
    let moved = (p - old) * r.w
    guard moved < -6 || moved > max(6, usual * 4) else { usual += (max(0, moved) - usual) * 0.3; return }
    // The film landed on its key frame, a little off the spot that was clicked: the run under way ends there.
    if clock - jumped < 10, abs(moved) < 60 {
      if var t = trail, t.t < 0.12 { t.x1 = r.x + r.w * p; trail = t }
      return
    }
    startTrail(p)
  }
  /// When the last run along the timeline began.
  private var jumped = -100.0

  /// The timeline was pressed: the knob sets off for that spot and, once there, follows the pointer.
  func beginDrag(_ p: Double) {
    guard let r = place(.seek), p.isFinite else { return }
    let far = abs(p - position) * r.w > 6
    position = p
    dragFrom = p
    dragged = false
    if far { startTrail(p) }
    draggingSeek = true
  }
  private var dragFrom = 0.0, dragged = false

  /// A jump too small to see still gets its light.
  func skipped(_ dir: Double) {
    if let t = trail, t.t < 0.15 { return }
    startTrail(min(1, max(0, position + dir * 0.0005)), way: dir)
  }
  private var usual = 0.0

  /// Let go. After a click the run that began with the press simply goes on; after a drag the light lands on the knob.
  func endDrag() {
    guard draggingSeek else { return }
    draggingSeek = false
    guard dragged else { return }
    startTrail(position, way: dragDir)
    trail?.land = true
  }

  /// Runs from where the knob is now, also in the middle of an earlier run: it never leaps back.
  private func startTrail(_ b: Double, way: Double? = nil) {
    guard let r = place(.seek) else { return }
    jumped = clock
    let x1 = r.x + r.w * b, x0 = knob ?? x1, dir: Double = way ?? (x1 >= x0 ? 1 : -1)
    let short = abs(x1 - x0) < 120
    trail = Trail(x0: x0, x1: x1, vx0: short ? max(r.x, min(r.x + r.w, x1 - dir * 120)) : x0, hx: x0)
    trigger(.seek)
  }

  func set(volume v: Double, shown: Bool = true) {
    guard abs(v - volume) > 1e-6 else { return }
    volumeMove = abs(v - volume)
    volume = v
    guard shown else { return }
    let s = now[ISAThemeKey.volS.index]
    if s.aT < 0 { trigger(.volS) } else if s.aT > 0.3 { now[ISAThemeKey.volS.index].el = 0.05; now[ISAThemeKey.volS.index].aT = 0.05 }
  }

  /// Starts a control's effect, with its delay and echoes.
  func trigger(_ k: ISAThemeKey, at p: (x: Double, y: Double)? = nil) {
    let c = control(k), n = still ? 0 : Int(c.echo.rounded()), wait = still ? 0 : c.delay
    for e in 0...n {
      if e == 0, wait <= 0 { fire(k, at: p) } else { queue.append((k, clock + wait + Double(e) * c.gap)) }
    }
  }

  // MARK: An effect begins

  /// Where a cast can go: sideways if the row has room, otherwise up and a little to the side.
  private func cast(_ k: ISAThemeKey, _ r: ISAThemePlace, need: Double, reach rc: Double, mirror: Bool) -> (Double, Double, Double, Double) {
    var lg = 1e4, rg = 1e4, most = 0.0, least = 1e4
    for k2 in ISAThemeKey.allCases where k2 != .seek {
      guard let q = place(k2) else { continue }
      most = max(most, q.x + q.w); least = min(least, q.x)
      if k2 == k || abs(q.cy - r.cy) > 24 { continue }
      if q.x + q.w <= r.x { lg = min(lg, r.x - q.x - q.w) } else if q.x >= r.x + r.w { rg = min(rg, q.x - r.x - r.w) }
    }
    lg = min(lg, r.x - least + 14); rg = min(rg, most + 14 - r.x - r.w)
    var d: Double = rg >= lg ? 1 : -1
    if mirror, (d > 0 ? lg : rg) >= need { d = -d }
    if max(lg, rg) >= need, (d > 0 ? rg : lg) >= need { return (d * rc, 0, d > 0 ? r.x + r.w - 2 : r.x + 2, r.cy) }
    d = mirror ? -1 : 1
    let dx = d * 0.6, dy = -1.0, l = hypot(dx, dy) / 0.44
    return (dx / l * rc, dy / l * rc, r.cx + d * r.w * 0.18, r.y + 3)
  }

  private func fire(_ k: ISAThemeKey, at point: (x: Double, y: Double)?) {
    let first = particles.count
    begin(k, at: point)
    for i in first..<max(first, particles.count) where particles[i].k == nil { particles[i].k = k }
  }

  private func begin(_ k: ISAThemeKey, at point: (x: Double, y: Double)?) {
    guard let r = place(k) else { return }
    let G = fire, c = control(k), f = options.character.effect(k, c.fx), act = f.id
    var s = now[k.index]
    defer { now[k.index] = s }
    let cx = r.cx, cy = r.cy, kind = r.round ? r.kind : 0, circ = r.round, R = r.r
    let p = point ?? (cx, r.y + r.h * 0.62)
    s.act = act; s.el = 0; s.aT = 0; s.win = f.window; s.life = f.life; s.rm = f.still
    s.side = (p.x - r.x < r.w / 2 ? 1 : -1) * (c.mirror ? -1 : 1)
    s.ix = p.x - r.x; s.iy = circ ? p.y - r.y : 0; s.cd = nil
    guard k.isButton else { return }
    let sp = c.sparks * min(1.6, c.str), sm = c.smoke * min(1.6, c.str), rc = c.reach, pal = ownPalette(k), D = c.dur
    func add(_ q: ISAThemeParticle) {
      guard particles.count <= 420 else { return }
      var q = q
      q.ts = 1 / D
      q.pal = pal
      particles.append(q)
    }
    func N(_ n: Double) -> Int { max(0, Int((n * sp).rounded())) }
    func M(_ n: Double) -> Int { max(0, Int((n * sm).rounded())) }
    if (!G && act == 2) || (G && act == 11) { s.cd = cast(k, r, need: G ? 70 : 120, reach: rc, mirror: c.mirror); s.side = s.cd!.0 >= 0 ? 1 : -1 }
    switch kind {
    case 1: s.a0 = k == .back || k == .fwd ? -.pi / 2 : .pi / 2; s.dir = k == .fwd ? 1 : k == .back ? -1 : 0
    case 2: s.a0 = -.pi / 2; s.dir = 1; s.spinV = 11 * (k == .play ? c.rspin : 1)
    default: s.a0 = 0; s.dir = 0
    }
    func puffUp(_ x: Double, _ y: Double, _ vx: Double, _ vy: Double, _ wait: Double, _ size: Double, life: Double = rnd(1.2, 1.7)) {
      add(.init(g: .smoke, x: x, y: y, vx: vx, vy: vy, age: -wait, life: life, s: size, ph: rnd(0, 6.3)))
    }
    if act == 0 {
      s.fT = 0; s.fEl = 0; s.bp = 0; s.ch = 1; s.gp = 0; s.sw = 0
      if still { return }
      if !G, kind != 1 {
        for i in 0..<M(6) {
          particles.append(.init(g: .haze, x: (kind == 2 ? cx : p.x) + rnd(-10, 10), y: (kind == 2 ? r.y + 4 : r.y + 2) + rnd(-2, 3), vx: rnd(-5, 5), vy: rnd(-11, -6),
                                 age: -Double(i) * 0.06, life: rnd(1.1, 1.4), s: rnd(9, 13), ph: rnd(0, 6.3), ts: 1 / D))
        }
      }
      if G {
        if kind == 1 {
          for _ in 0..<N(16) {
            let del = pow(any(), 1.3) * 0.34, a = s.a0 + (s.dir != 0 ? s.dir : any() < 0.5 ? -1 : 1) * (del / 0.34) * .pi * 1.1 + rnd(-0.1, 0.1)
            let d2 = s.dir != 0 ? s.dir : 1, v = rnd(70, 200), tx = -sin(a) * d2, ty = cos(a) * d2
            add(.init(g: .spark, x: cx + cos(a) * R, y: cy + sin(a) * R, vx: tx * v + cos(a) * rnd(10, 60), vy: ty * v + sin(a) * rnd(10, 60) - rnd(10, 50),
                      t: rnd(0.75, 0.95), age: -del, life: rnd(0.2, 0.45), s: 0.35 + pow(any(), 2) * 0.7, l: rnd(0.01, 0.02)))
          }
        }
        if kind == 2 {
          for _ in 0..<N(26) {
            let a = -Double.pi * 0.25 + rnd(-0.18, 0.18), v = rnd(110, 320), tx = -sin(a), ty = cos(a), j = rnd(-0.45, 0.25), q = R * 0.82
            add(.init(g: .spark, x: cx + cos(a) * q, y: cy + sin(a) * q, vx: (tx * cos(j) - ty * sin(j)) * v, vy: (tx * sin(j) + ty * cos(j)) * v - rnd(20, 80),
                      t: rnd(0.8, 1), age: -pow(any(), 1.5) * 0.32, life: rnd(0.22, 0.55), s: 0.4 + pow(any(), 2) * 0.9, l: rnd(0.012, 0.026)))
          }
        }
        for i in 0..<M(3) { puffUp((circ ? cx : p.x) + rnd(-8, 8), r.y + rnd(-2, 4), rnd(-4, 4), rnd(-14, -8), 0.45 + Double(i) * 0.16, rnd(6, 9), life: rnd(1.3, 1.8)) }
      }
      return
    }
    s.fT = -1; s.ff = 0; s.bp = 0; s.ch = 0; s.gp = 0; s.gI = 0; s.sw = 1
    if still { return }
    if iron {
      if k == .play { surge = runs ? min(1.6, c.str) : 0 }
      if act == 57 { missiles(r, c, f, side: s.side, sparks: N(8), add) }
      return
    }
    let ox = circ ? cx : p.x, d0 = c.own(f, 0), d1 = c.own(f, 1)
    func spark(_ x: Double, _ y: Double, _ vx: Double, _ vy: Double, _ wait: Double, _ life: Double = rnd(0.2, 0.45)) {
      add(.init(g: .spark, x: x, y: y, vx: vx, vy: vy, t: rnd(0.8, 1), age: -wait, life: life, s: 0.35 + pow(any(), 2) * 0.7, l: rnd(0.01, 0.022)))
    }
    func ember(_ x: Double, _ y: Double, _ vx: Double, _ vy: Double, _ wait: Double, _ life: Double) {
      add(.init(g: .ember, x: x, y: y, vx: vx, vy: vy, t: rnd(0.6, 0.95), age: -wait, life: life, s: 0.35 + pow(any(), 2) * 1.2, ph: rnd(0, 6.3), l: rnd(0.01, 0.03), drag: 2.4))
    }
    func puff(_ x: Double, _ y: Double, _ vx: Double, _ vy: Double, _ wait: Double, _ size: Double = rnd(6, 9)) {
      add(.init(g: G ? .smoke : .darkSmoke, x: x, y: y, vx: vx, vy: vy, age: -wait, life: rnd(1.1, 1.6), s: size, ph: rnd(0, 6.3), drag: G ? nil : 2.4, gl: G ? 0 : rnd(0.3, 0.7)))
    }
    func mote(_ x: Double, _ y: Double, _ vx: Double, _ vy: Double, _ wait: Double) {
      add(.init(g: .mote, x: x, y: y, vx: vx, vy: vy, t: rnd(0.7, 0.95), age: -wait, life: rnd(0.6, 1.1), s: rnd(0.7, 1.3), ph: rnd(0, 6.3), free: true))
    }
    func times(_ n: Int, _ body: (Int) -> Void) { for i in 0..<max(0, n) { body(i) } }
    if G {
      switch act {
      case 1:
        let ex = circ ? cx + cos(s.a0) * r.rt : s.side > 0 ? r.x + r.w - 6 : r.x + 6
        let ey = circ ? cy + sin(s.a0) * r.rt : cy + (r.h / 2 - 13) * sin(1.5 * .pi + 0.6)
        times(N(14)) { _ in spark(ex, ey, (s.side * rnd(40, 200) * (circ ? 0 : 1) + (circ ? rnd(-120, 120) : 0)) * rc, rnd(-160, 20) * rc, 0.13 + rnd(0, 0.05) / D) }
      case 2:
        let sv = max(0.32, min(1, min(r.w, r.h * 2.2) / 120)), hx = circ ? R + 6 : r.w / 2 + 4, hy = circ ? R + 6 : r.h / 2 + 8
        times(N(56)) { _ in
          let a = rnd(-.pi * 1.08, .pi * 0.08) + (circ ? rnd(-0.5, 0.5) : 0), u = 0.3 + 0.75 * any().squareRoot(), x = cos(a), y = sin(a)
          add(.init(g: .ember, x: ox + x * 3, y: cy + y * 2, vx: x * u * hx * 2.5 * rc * (ox > cx + 8 || ox < cx - 8 ? 1.15 : 1), vy: y * u * hy * 2.6 * rc - rnd(4, 14),
                    t: rnd(0.74, 1), age: -rnd(0, 0.04), life: rnd(0.9, 1.7), s: (0.55 + pow(any(), 2) * 1.5) * d1 * (sv < 0.6 ? 0.85 : 1.15), ph: rnd(0, 6.3), l: rnd(0.01, 0.03), drag: 2.6))
        }
        times(N(14)) { _ in let a = rnd(-.pi, .pi), v = rnd(110, 260) * rc * sv; spark(ox, cy, cos(a) * v, sin(a) * v - 40 * sv, rnd(0, 0.04), rnd(0.18, 0.4)) }
        times(M(3)) { i in puff(ox + rnd(-6, 6), r.y + rnd(0, 6), rnd(-6, 6), rnd(-14, -8), 0.3 + Double(i) * 0.12) }
      case 4:
        times(N(9)) { i in
          let u = min(1, Double(i) / 8), wait = 0.38 / d1 * (1 - (1 - u).squareRoot())
          var x = s.side > 0 ? r.x + 6 + (r.w - 12) * u : r.x + r.w - 6 - (r.w - 12) * u, y = r.y + r.h - 11
          if circ { let a = s.a0 + (s.dir != 0 ? s.dir : 1) * u * .pi * 2; x = cx + cos(a) * R; y = cy + sin(a) * R }
          spark(x, y, -s.side * rnd(30, 140) * (circ ? 0 : 1) + (circ ? rnd(-90, 90) : 0), rnd(-150, -30), wait, rnd(0.15, 0.35))
        }
        times(M(5)) { i in
          let u = min(1, (Double(i) + 0.5) / 5), x = circ ? cx + rnd(-R, R) : s.side > 0 ? r.x + r.w * u : r.x + r.w * (1 - u)
          puffUp(x, r.y + r.h * 0.4, rnd(-5, 5), rnd(-12, -6), 0.08 + u * 0.4 / d1, rnd(5, 8))
        }
      case 6:
        times(Int((30 * d0).rounded())) { i in
          let x = circ ? cx + rnd(-R, R) : r.x + rnd(6, r.w - 6), y = circ ? cy + rnd(-R * 0.5, R * 0.8) : i % 2 == 1 ? r.y + rnd(3, 8) : r.y + r.h - rnd(3, 8)
          let far = hypot(x - ox, y - cy) / (circ ? R : r.w * 0.6 * rc)
          add(.init(g: .ash, x: x, y: y, vx: rnd(-12, 12), vy: rnd(-10, 6), age: -(0.08 + min(1, far) * 0.55 + rnd(0, 0.12)), life: rnd(0.9, 1.5), s: rnd(1.3, 2.8), ph: rnd(0, 6.3)))
        }
        times(N(8)) { _ in ember(circ ? cx + rnd(-R, R) : r.x + rnd(8, r.w - 8), r.y + r.h * rnd(0.75, 0.95), rnd(-10, 10), rnd(-30, -10), rnd(1.15, 1.8), rnd(0.6, 1.2)) }
        times(M(4)) { i in puffUp(ox + rnd(-14, 14), cy, rnd(-6, 6), rnd(-10, -4), 0.2 + Double(i) * 0.1, rnd(7, 10)) }
      case 10:
        times(N(26)) { _ in let o = r.outline(any(), 2), a = o.a - .pi / 2, v = rnd(50, 150) * rc; ember(o.x, o.y, cos(a) * v, sin(a) * v - 30, rnd(0.02, 0.18) / d1, rnd(0.6, 1.3)) }
        times(M(4)) { i in puff(cx + rnd(-R, R) * (circ ? 1 : 2), r.y - 4, rnd(-5, 5), rnd(-14, -8), 0.45 + Double(i) * 0.12, rnd(7, 10)) }
      case 11:
        let hw = circ ? R : r.w / 2, mx = cx - s.side * (hw - 3), my = circ ? cy + R * 0.25 : cy + r.h * 0.15
        times(Int(d0.rounded())) { j in
          times(N(7)) { _ in spark(mx, my, s.side * rnd(90, 220) * rc, rnd(-70, 10), Double(j) * 0.22 + rnd(0, 0.04), rnd(0.15, 0.32)) }
          times(M(2)) { _ in puff(mx + s.side * rnd(6, hw), my - 2, s.side * rnd(8, 20), rnd(-10, -5), Double(j) * 0.22 + 0.12, rnd(4, 6)) }
        }
      case 13:
        times(N(22)) { _ in let u = any(); ember(s.side > 0 ? r.x + r.w * u : r.x + r.w * (1 - u), (circ ? cy - R * 0.8 : r.y) + rnd(-2, 3), rnd(-10, 10), rnd(-80, -30) * rc, u * 0.6 / d0, rnd(0.7, 1.5)) }
        times(M(4)) { i in let u = min(1, (Double(i) + 0.5) / 4); puff(s.side > 0 ? r.x + r.w * u : r.x + r.w * (1 - u), r.y, rnd(-4, 4), rnd(-14, -8), u * 0.6 / d0 + 0.2, rnd(6, 9)) }
      case 17:
        times(M(4)) { i in puff(cx + rnd(-r.w * 0.3, r.w * 0.3), r.y, rnd(-4, 4), rnd(-12, -6), 0.6 + Double(i) * 0.25, rnd(7, 10)) }
        times(N(8)) { _ in ember(cx + rnd(-r.w * 0.4, r.w * 0.4), r.y + 2, rnd(-8, 8), rnd(-40, -15), 0.4 + rnd(0, 0.6), rnd(1, 1.8)) }
      case 18:
        times(N(12)) { _ in let o = r.outline(any(), 2); spark(o.x, o.y, rnd(-60, 60), rnd(-80, 10), 0.92 + rnd(0, 0.1), rnd(0.25, 0.5)) }
      default: break
      }
    } else {
      switch act {
      case 2:
        let x = cx - s.side * ((circ ? R : r.w / 2) - 4), y = cy + (circ ? R * 0.15 : r.flush && r.w < 80 ? (r.w > r.h * 1.2 ? 2 : r.h * 0.04) : r.h * 0.3)
        times(M(10)) { _ in
          let off = rnd(-1, 1) * (circ ? R * 0.2 : min(r.h * 0.08, 3)) * d1
          add(.init(g: .darkSmoke, x: x + s.side * rnd(4, circ ? R : r.w * 0.5), y: y + off, vx: s.side * rnd(25, 70) * rc, vy: off * 0.5 - rnd(1, 4), age: -rnd(0.04, 0.2),
                    life: rnd(0.8, 1.2), s: rnd(4, 7), ph: rnd(0, 6.3), drag: 3.2, gl: rnd(0.5, 1.1)))
        }
        times(N(8)) { _ in
          let v = rnd(60, 130) * rc * (circ ? 0.6 : min(1, r.w / 150))
          add(.init(g: .mote, x: x, y: y, vx: s.side * v, vy: s.side * 0.15 * rnd(-40, 40), t: rnd(0.7, 0.95), age: -rnd(0.04, 0.14), life: rnd(0.35, 0.55), s: rnd(0.7, 1.2), ph: rnd(0, 6.3), drag: 2.2))
        }
      case 1:
        times(N(8)) { _ in
          let a = rnd(0, 6.3), q = (kind == 1 ? 12 : kind == 2 ? 22 : 9) * rc + 8
          mote((circ ? cx : r.icon ?? r.x + 24) + cos(a) * q, cy + sin(a) * q, cos(a) * 30, sin(a) * 30 - 10, rnd(0.05, 0.2))
        }
      case 4: times(M(3)) { i in puff(cx + rnd(-r.w * 0.3, r.w * 0.3), r.y, rnd(-4, 4), rnd(-12, -6), 0.9 + Double(i) * 0.1, rnd(7, 10)) }
      case 20: times(N(10)) { _ in mote(cx + rnd(-r.w * 0.4, r.w * 0.4), (circ ? cy - R : r.y) + 1, rnd(-30, 30), rnd(-70, -20), rnd(0, 0.2)) }
      case 21: times(8) { _ in let a = rnd(0, 6.3); mote(cx + cos(a) * 6, cy + sin(a) * 4, cos(a) * 60 * rc, sin(a) * 40 * rc - 10, 1.15 / d1 * 0.9) }
      case 22:
        let x = p.x, y = cy + (circ ? 0 : r.h * 0.15)
        times(N(24)) { _ in
          let a = -Double.pi / 2 + rnd(-1.2, 1.2), v = rnd(120, 320) * rc
          add(.init(g: .spark, x: x, y: y, vx: cos(a) * v, vy: sin(a) * v, t: rnd(0.85, 1), age: -rnd(0, 0.03), life: rnd(0.5, 0.9), s: 0.4 + any() * 0.6, l: rnd(0.01, 0.02), floor: r.y + r.h + 6))
        }
        times(M(3)) { i in puff(x + rnd(-8, 8), y - 6, rnd(-6, 6), rnd(-14, -8), 0.15 + Double(i) * 0.12, rnd(7, 10)) }
      case 24: times(N(16)) { _ in let o = r.outline(any(), 6 * rc); mote(o.x, o.y, rnd(-25, 25), rnd(-45, -10), 0.95 + rnd(0, 0.15)) }
      case 25: times(N(6)) { _ in mote(cx + rnd(-r.w * 0.35, r.w * 0.35), r.y, rnd(-10, 10), rnd(-60, -30), rnd(0.1, 0.5)) }
      case 26: times(N(10)) { _ in let a = rnd(0, 6.3); mote(cx + cos(a) * 4, cy + sin(a) * 3, cos(a) * 90, sin(a) * 60 - 10, 1.08 + rnd(0, 0.05)) }
      default: break
      }
    }
  }

  /// Micro-missiles: along the bands above and below the label, or round a ring. The shader lights the lacquer under the same paths.
  private func missiles(_ r: ISAThemePlace, _ c: ISAThemeControl, _ f: ISAThemeTables.Effect, side: Double, sparks: Int, _ add: (ISAThemeParticle) -> Void) {
    let n = Int(c.own(f, 0).rounded()), curve = c.own(f, 1), rc = c.reach
    for i in 0..<max(0, n) {
      let up: Double = i % 2 == 1 ? -1 : 1
      var x: Double, y: Double, a: Double, v: Double, turn: Double
      if r.round {
        let q = r.r * 0.86, a0 = -Double.pi / 2 + Double(i) * 2 * .pi / Double(n)
        x = r.cx + cos(a0) * q; y = r.cy + sin(a0) * q; a = a0 + side * .pi / 2; v = q * (4.2 + 2 * rc); turn = side * v / q
      } else {
        let plate = r.kind == 0, band = plate ? max(5, r.h / 2 - 13.2) : max(3.6, min(6, r.h / 2 - 1.7 - (r.w > 50 ? 15.5 : 10)))
        x = side > 0 ? r.x + 5 : r.x + r.w - 5
        y = r.cy + up * (r.h / 2 - (plate ? 2.2 : 0.9) - band / 2)
        a = side > 0 ? 0 : .pi
        v = (r.w - 16) / (0.4 * ISAThemeParticle.pop) * (0.6 + 0.4 * rc) * rnd(0.95, 1) * (plate ? 1 : 0.8)
        turn = side * up * (plate ? 0.25 : 0.06) * curve
      }
      add(.init(g: .missile, x: x, y: y, vx: cos(a) * v, vy: sin(a) * v, age: -(Double(i) * 0.055 + rnd(0, 0.02)), life: 0.4,
                turn: turn, big: r.kind == 0 ? 1 : 0.75, pops: sparks, flush: r.flush))
    }
  }

  // MARK: A step in time

  /// Duration and motion curve bend the effect's own clock.
  private func bend(_ el: Double, _ D: Double, _ win: Double, _ curve: Int) -> Double {
    let u = el / (win * D)
    if u >= 1 { return win + (el - win * D) / D }
    switch curve {
    case 1: return win * (1 - pow(1 - u, 1.8))
    case 2: return win * pow(u, 1.7)
    case 3: return win * (u < 0.3 ? u / 0.3 * 0.55 : u < 0.75 ? 0.55 + (u - 0.3) / 0.45 * 0.15 : 0.7 + (u - 0.75) / 0.25 * 0.3)
    default: return win * u
    }
  }

  func step(_ dt: Double) {
    let G = fire, red = still
    if !red { time += dt }
    clock += dt
    if !queue.isEmpty {
      let due = queue.filter { clock >= $0.at }
      queue.removeAll { clock >= $0.at }
      due.forEach { fire($0.k, at: nil) }
    }
    dragGlow = approach(dragGlow, draggingSeek && dragged ? min(1, 0.45 + abs(speed) / 260) : 0, dt, 0.06, 0.25)
    if abs(speed) > 8 { dragDir = speed < 0 ? -1 : 1 }
    volumeHold = approach(volumeHold, draggingVolume ? 1 : 0, dt, 0.08, 0.4)
    volumeMove *= exp(-dt / 0.08)
    if iron {
      if let b = bound, clock > b.until { bound = nil }
      power = red ? (runs ? 1 : 0) : approach(power, runs ? 1 : 0, max(dt, 1e-4), 0.45, 0.16)
      if !red { chase += dt * (0.6 + 1.6 * power) * options["pulse"] + dt * now[ISAThemeKey.play.index].spinV * 0.5 }
      surge *= exp(-dt / 0.45)
    }

    for k in ISAThemeKey.allCases {
      guard let r = place(k) else { continue }
      let c = control(k)
      var s = now[k.index]
      s.h = approach(s.h, hovered == k || held.contains(k) ? 1 : 0, dt, 0.28, 0.75)
      s.press = approach(s.press, pressed == k ? 1 : 0, dt, 0.05, 0.12)
      s.on = approach(s.on, k == .fill && filled ? 1 : 0, dt, 0.5, 1.2)
      if s.fT >= 0 {
        s.fEl += dt
        let t = red ? s.fEl : bend(s.fEl, c.dur, 1.6, c.curve), st = min(c.str, 1.8)
        s.fT = t
        s.ff = (1 - exp(-t / 0.08)) * exp(-max(0, t - 0.45) / 1.05) * st
        s.bp = red ? 1 : (1 - exp(-t / 0.38)) * min(1.6, c.reach)
        s.ch = (t < 1.4 ? 1 : exp(-(t - 1.4) / 1.1)) * (G ? own(k, 1) : 1)
        s.gp = red ? 1 : isaEaseInOut(t / 0.45)
        s.gI = (t < 0.55 ? 1 : exp(-(t - 0.55) / 1.1)) * min(st, 1.5)
        s.sw = red ? 1 : isaEaseOut(t / (k == .play ? 0.42 : r.kind == 1 ? 0.6 : 0.34))
        if t > 7 { s.fT = -1; s.ff = 0; s.bp = 0; s.ch = 0; s.gp = 0; s.gI = 0; s.sw = 1 }
      }
      s.lit = 0
      if s.aT >= 0 {
        s.el += dt
        let a = red ? s.rm : bend(s.el, c.dur, s.win, c.curve)
        s.aT = max(0, a)
        if iron, a >= 0 {
          s.lit = (red ? 0.6 : isaClamp(a / 0.06) * exp(-max(a - s.win * 0.5, 0) / 0.4) * 0.7) * min(c.str, 1.5)
        } else if !G, a >= 0 {
          var l = 0.0
          if red { l = s.act != 0 ? 0.6 : 0 }
          else if s.act == 1 { l = isaClamp(a / 0.06) * exp(-max(a - 0.25, 0) / 0.6) * 0.9 }
          else if s.act == 2 { l = isaClamp(a / 0.05) * exp(-a / 0.6) * 0.7 }
          else if s.act == 4 { l = a < 0.55 ? 0 : isaClamp((a - 0.55) / 0.2) * exp(-max(a - 0.9, 0) / 0.7) }
          else if s.act >= 20 { l = isaClamp(a / 0.08) * exp(-max(a - s.win * 0.6, 0) / 0.4) * 0.6 }
          s.lit = l * min(c.str, 1.5)
        }
        if s.el > s.life * c.dur || (red && a < 0) { s.aT = -1 }
      }
      s.cT = approach(s.cT, max(s.ff * 0.98, s.h * (k == .play ? 0.36 : 0.45)) * (k == .play ? c.rheat : 1), dt, 0.09, k == .play ? 1.5 : 1)
      if !red { s.spinV *= exp(-dt / 0.85); s.spin += s.spinV * dt }

      if k.isButton {
        let fx = s.aT >= 0 && s.act >= 10 ? isaClamp(1 - s.aT / (s.win * 1.3)) * 0.55 * min(c.str, 1.5) : 0
        let hot = G ? isaClamp(s.ff * 0.95 + s.h * 0.38 + s.cT * 0.25 + s.on * 0.12 + fx)
          : isaClamp(s.ff * 0.8 + s.h * 0.42 + s.gI * s.gp * 0.3 + s.on * 0.15 + s.lit * 0.6 + fx * 0.6)
        s.heat = isaClamp(hot * (0.45 + 0.55 * min(c.glow, 1.8)) + s.h * 0.1)
        s.dip = 0
        s.tint = nil
        s.shade = s.aT >= 0 && [53, 54, 59, 60, 62].contains(s.act) ? isaClamp(1 - s.aT / (s.win * 1.2)) : 0
        if s.aT >= 0, !red {
          if !G, s.act == 22, s.aT >= 0.02 { s.dip = exp(-(s.aT - 0.02) / 0.12) * own(k, 1) * 1.8 }
          if G, s.act == 17 {
            let env = isaClamp(s.aT / 0.5) * (1 - isaClamp((s.aT - 0.5 - own(k, 0)) / 1.3))
            if env > 0.02 {
              let lab = SIMD3<Double>(239, 231, 222) / 255
              s.tint = lab + ((ownPalette(k) ?? palette).at(0.3 + 0.5 * env) - lab) * isaClamp(env * 0.6)
            }
          }
        }
      }
      now[k.index] = s
    }

    if let r = place(.seek) {
      let c = control(.seek), target = r.x + r.w * position
      var next: Double
      if var t = trail {
        let before = red ? 0 : isaEaseOut(t.t / 0.5)
        t.t += dt / c.dur
        // The end of the run follows softly: the pointer, the film landing a little off, or the film playing on.
        t.x1 = red ? target : t.x1 + (target - t.x1) * (1 - exp(-dt / (draggingSeek ? 0.03 : 0.14)))
        let u = red ? 1 : isaEaseOut(t.t / 0.5)
        // By its share of the way that is left, so a pointer that turns round mid-run never throws the knob the wrong way.
        let from = knob ?? t.x0
        next = u < 1 ? from + (t.x1 - from) * (u - before) / max(1e-6, 1 - before) : t.x1
        t.hx = t.vx0 + (t.x1 - t.vx0) * u
        t.i = t.t < 0.5 ? 1 : exp(-(t.t - 0.5) / 0.75)
        trail = t.t > 4.5 ? nil : t
      } else {
        next = knob.map { red ? target : $0 + (target - $0) * (1 - exp(-dt / (draggingSeek ? 0.03 : 0.14))) } ?? target
      }
      let v = knob == nil ? 0 : (next - knob!) / max(dt, 1e-3)
      speed = approach(speed, v, dt, 0.05, 0.18)
      if let knob { wheel += (next - knob) / 9 }
      knob = next
      seekHover = approach(seekHover, hovered == .seek || draggingSeek ? 1 : 0, dt, 0.15, 0.4)
    }
    if red { particles.removeAll() } else { spawn(dt); drift(dt) }
  }

  /// Moves sparks, embers and smoke on.
  private func drift(_ dt: Double) {
    let T = time, G = fire, wind = options["wind"]
    var kept: [ISAThemeParticle] = [], more: [ISAThemeParticle] = []
    kept.reserveCapacity(particles.count)
    for var o in particles {
      let d = dt * o.ts
      o.age += d
      if o.age >= o.life { continue }
      if o.age < 0 { kept.append(o); continue }
      switch o.g {
      case .haze, .darkSmoke, .smoke:
        let dg = o.drag ?? 1.2
        o.vx = (o.vx + sin(T * 1.1 + o.ph + o.age * 2) * 14 * d) * exp(-dg * d)
        o.vy *= exp(-(o.drag != nil ? dg * 0.8 : 0.6) * d)
        if o.g == .smoke { o.vy -= 4 * d }
        o.s += 9 * d
      case .ash:
        o.vy += 40 * d
        o.vx = (o.vx + sin(T * 3 + o.ph) * 30 * d) * exp(-2 * d)
      case .spark:
        o.vy += 520 * d; o.vx *= exp(-2.2 * d); o.t *= exp(-d / 0.35)
        if let f = o.floor, o.y > f, o.vy > 0 { o.y = f; o.vy *= -0.35; o.vx *= 0.6 }
      case .ember:
        let dr = o.drag ?? 1.3
        o.vy -= 50 * o.t * d
        o.vx = (o.vx + sin(T * 1.9 + o.ph + o.y * 0.045) * 70 * d + (G ? wind : 0) * 40 * d) * exp(-dr * d)
        o.vy *= exp(-(o.drag != nil ? dr * 0.7 : 0.8) * d); o.t *= exp(-d / 0.8)
      case .mote:
        o.vy -= 6 * d
        o.vx = (o.vx + sin(T * 1.2 + o.ph) * 22 * d + (G ? 0 : wind) * 20 * d) * exp(-(o.free ? 3 : 1.6) * d)
        o.vy *= exp(-0.5 * d); o.t *= exp(-d / 1.4)
      case .flare:
        o.vx *= exp(-5 * d); o.vy = o.vy * exp(-5 * d) + 60 * d; o.t *= exp(-d / 0.25)
      case .missile:
        if o.age / o.life < ISAThemeParticle.pop {
          let a = atan2(o.vy, o.vx) + o.turn * d, v = hypot(o.vx, o.vy)
          o.vx = cos(a) * v; o.vy = sin(a) * v
          o.path.append([o.x + o.vx * d, o.y + o.vy * d])
          if o.path.count > 16 { o.path.removeFirst() }
        } else {
          // It ends in a small ring and a few sparks.
          o.vx = 0; o.vy = 0
          for _ in 0..<o.pops {
            let a = rnd(0, 6.3), v = rnd(25, 60) * (o.flush ? 0.35 : 1)
            more.append(.init(g: .flare, x: o.x, y: o.y, vx: cos(a) * v, vy: sin(a) * v, life: rnd(0.12, 0.26), s: 0.7, l: 0.02, ts: o.ts, pal: o.pal, k: o.k))
          }
          o.pops = 0
        }
      }
      o.x += o.vx * d; o.y += o.vy * d
      kept.append(o)
    }
    particles = kept + more
  }

  // MARK: Embers, motes and sparks that keep coming

  private func emit(_ rate: Double, _ dt: Double, _ body: () -> Void) {
    var n = rate * dt
    while n > 1 { body(); n -= 1 }
    if n > 0, any() < n { body() }
  }

  private func bit(_ x: Double, _ y: Double, _ f: Double, _ pal: ISAThemePalette?, _ k: ISAThemeKey? = nil, heat: Double = 1) {
    guard particles.count <= 380 else { return }
    particles.append(fire
      ? .init(g: .ember, x: x, y: y, vx: rnd(-22, 22), vy: rnd(-75, -22) * f, t: rnd(0.45, 0.82) * (0.85 + 0.15 * f) * heat, age: -rnd(0, 0.04), life: rnd(0.9, 2.4),
              s: 0.3 + pow(any(), 2.2) * 1.3, ph: rnd(0, 6.3), l: rnd(0.008, 0.03), pal: pal, k: k)
      : .init(g: .mote, x: x, y: y, vx: rnd(-8, 8), vy: rnd(-34, -14) * f, t: rnd(0.6, 0.95), life: rnd(1.4, 2.8), s: rnd(0.7, 1.3), ph: rnd(0, 6.3), pal: pal, k: k))
  }

  private func spawn(_ dt: Double) {
    if iron { return }
    guard let seek = place(.seek) else { return }
    let G = fire, o = options, idle = o["idle"] != 0
    for k in ISAThemeKey.allCases where k.isButton {
      guard let q = place(k) else { continue }
      let s = now[k.index], c = control(k), pal = ownPalette(k)
      if q.kind == 0 || q.kind == 3 {
        let spread = (s.bp * 1.1 + 0.08) * q.w
        if G { emit(34 * s.ff * c.sparks, dt) { bit(max(q.x + 6, min(q.x + q.w - 6, s.ix + q.x + (any() - 0.5) * 2 * spread * pow(any(), 0.7))), q.y + rnd(-2, 4), 1, pal, k) } }
        if G, let p = pointer, s.h > 0.3 { emit(1.2 * s.h, dt) { bit(max(q.x + 8, min(q.x + q.w - 8, p.x + rnd(-22, 22))), q.y + 1, 0.7, pal, k) } }
      } else if q.kind == 2 {
        emit((G ? 26 : 8) * s.ff * c.sparks, dt) {
          var a = s.dir != 0 ? s.a0 + s.dir * any() * s.sw * .pi * 2 : s.a0 + (any() < 0.5 ? -1 : 1) * any() * s.sw * .pi
          if sin(a) > 0.2 { a = -a }
          bit(q.cx + cos(a) * q.r, q.cy + sin(a) * q.r, 1, pal, k)
        }
      }
      if idle, c.idle {
        if G { emit(0.9 * o["idleI"] * o["embers"] * c.idleL * (q.kind == 2 ? 1.5 : 1), dt) { bit(q.round ? q.cx + rnd(-12, 12) : q.x + rnd(10, q.w - 10), q.round ? q.cy - q.r + 1 : q.y + 1, 0.4, pal, k, heat: 0.72) } }
        else { emit(0.3 * o["motes"] * c.idleL, dt) { bit(q.round ? q.cx + rnd(-10, 10) : q.x + rnd(8, q.w - 8), q.round ? q.cy - q.r + 2 : q.y + 2, 0.5, pal, k) } }
      }
      // Spark grinder: the contact point travels along the edge.
      if G, s.aT >= 0, s.act == 15, s.aT < 0.85 {
        let u = isaClamp(s.aT / 0.8), travel = own(k, 1), ang = own(k, 0) * .pi / 180
        var x: Double, y: Double, tx: Double, ty: Double
        if q.round {
          let a = -Double.pi / 2 - s.side * 0.5 + s.side * travel * u * 2.4
          x = q.cx + cos(a) * q.r; y = q.cy + sin(a) * q.r; tx = -sin(a) * s.side; ty = cos(a) * s.side
        } else {
          let xs = max(q.x + 8, min(q.x + q.w - 8, q.x + s.ix))
          x = max(q.x + 8, min(q.x + q.w - 8, xs + s.side * travel * q.w * 0.5 * u)); y = q.y + 1; tx = s.side; ty = 0
        }
        emit(240 * c.sparks * min(c.str, 1.5), dt) {
          guard particles.count <= 420 else { return }
          let a = atan2(-abs(ty) - 0.35, -tx) - ang * 0.5 * (tx < 0 ? -1 : 1) + rnd(-ang, ang) * 0.5, v = rnd(140, 380) * c.reach
          particles.append(.init(g: .spark, x: x, y: y, vx: cos(a) * v, vy: sin(a) * v, t: rnd(0.85, 1), life: rnd(0.2, 0.5), s: 0.3 + pow(any(), 2) * 0.7, l: rnd(0.012, 0.024), ts: 1 / c.dur, pal: pal, k: k))
        }
      }
    }

    let sy = seek.cy, c = control(.seek), si = c.idle ? c.idleL : 0, pal = ownPalette(.seek)
    guard let kx = knob else { return }
    func fly(_ x: Double, _ y: Double, _ a: Double, _ v: Double, _ life: Double, big: Bool, floor: Double, _ pal: ISAThemePalette?, small: Double = 0.3, range: Double = 0.45, ts: Double = 1) {
      guard particles.count <= 420 else { return }
      particles.append(.init(g: .spark, x: x, y: y, vx: cos(a) * v, vy: sin(a) * v, t: rnd(0.88, 1), life: life * (big ? 1.4 : 1), s: big ? rnd(0.8, 1.1) : small + any() * range,
                             l: rnd(0.014, 0.026), floor: floor, ts: ts, pal: pal))
    }
    if G, let t = trail, t.i > 0.05 {
      let dr: Double = t.x1 >= t.x0 ? 1 : -1
      emit(60 * t.i * c.sparks * (c.fx == 0 ? own(.seek, 0) : 1), dt) { bit(t.hx - dr * pow(any(), 1.6) * min(160, abs(t.hx - t.vx0) + 10), sy + rnd(-3, 2), rnd(0.5, 1.1), pal) }
      if c.fx == 31, t.t < 0.65 {
        let high = own(.seek, 0), ramp = isaClamp(t.t / 0.05) * (1 - isaClamp((t.t - 0.4) / 0.25))
        emit(260 * c.sparks * ramp, dt) {
          let low = any() < 0.45, a = low ? (dr > 0 ? .pi : 0) - dr * rnd(0.12, 0.5) : -.pi / 2 - dr * rnd(0.35, 1.1)
          fly(t.hx + rnd(-2, 2), sy - 1.5, a, (low ? rnd(120, 260) : rnd(110, 240)) * high, rnd(0.3, 0.7), big: any() < 0.15, floor: sy - 0.5, pal)
        }
      }
    }
    if G, c.fx == 31, dragGlow > 0.05 {
      let high = own(.seek, 0)
      emit(170 * c.sparks * dragGlow * min(c.str, 1.5), dt) {
        fly(kx + rnd(-2, 2), sy - 4, -.pi / 2 - dragDir * rnd(0.15, 0.75) + rnd(-0.25, 0.25), rnd(110, 250) * high, rnd(0.35, 0.7), big: any() < 0.18, floor: sy - 0.5, pal)
      }
    }
    if G {
      let v = abs(speed)
      if v > 60 { emit(min(40, v * 0.05) * c.sparks, dt) { bit(kx - (speed < 0 ? -1 : 1) * pow(any(), 1.5) * rnd(0, 40) + rnd(-5, 5), sy + rnd(-6, 3), rnd(0.35, 1.1), pal) } }
      emit((0.5 + (idle ? 1.4 * o["idleI"] * o["embers"] : 0)) * si, dt) { bit(kx - pow(any(), 1.5) * 70 + rnd(-4, 4), sy - 5, 0.45, pal, heat: 0.8) }
      let style = o["style"], x0 = seek.x
      emit(o["inten"] * (style == 3 ? 7 : style == 1 ? 3 : 2.2) * o["embers"] * si, dt) {
        let x = o["region"] == 1 ? kx - pow(any(), 1.4) * 150 : kx - pow(any(), 1.6) * (kx - x0)
        if x >= x0 + 4 { bit(x, sy - 3, style == 3 ? 0.55 : 0.7, pal, heat: style == 3 ? 0.8 : 1) }
      }
    } else if idle {
      emit(0.6 * o["motes"] * si, dt) { bit(kx - rnd(0, 120), sy + rnd(-2, 3), 0.5, pal) }
    }
    if G, let v = place(.volS) {
      let c = control(.volS), a = now[ISAThemeKey.volS.index].aT
      let moving = a >= 0 ? max(min(1, volumeMove * 60), a < 0.7 ? 0.85 * (1 - a / 0.7) : 0) : 0
      if c.fx == 41, moving > 0.02 {
        let x = v.x + 5 + (v.w - 10) * volume, y = v.cy, pal = ownPalette(.volS), fast = own(.volS, 0)
        emit(240 * c.sparks * c.str * moving, dt) {
          fly(x + rnd(-2, 2), y - 2, -.pi / 2 + rnd(-1.2, 1.2), rnd(70, 200) * fast, rnd(0.3, 0.6), big: any() < 0.2, floor: y + 2, pal, small: 0.35, range: 0.55, ts: 1 / c.dur)
        }
      }
    }
  }

  // MARK: What the shader needs

  /// Where outlines, flames and sparks are: drawn at full sharpness on a large screen. Areas that lie close are joined
  /// when that is no more to draw, so hardly a pixel is painted twice.
  func sharpAreas() -> [CGRect] {
    var all: [CGRect] = []
    for k in ISAThemeKey.allCases {
      guard let p = place(k) else { continue }
      let s = now[k.index], busy = s.ff > 0.002 || s.aT >= 0 || s.fT >= 0 || s.press > 0.002
      if p.kind == 4, iron {
        // An armoured rail over its whole length; the reticle and the landing light reach a little further.
        let m = busy || trail != nil || dragGlow > 0.02 ? 24.0 : 13
        all.append(CGRect(x: p.x - 12, y: p.cy - m, width: p.w + 24, height: 2 * m))
      } else if p.kind == 4 {
        // Only the played part burns: the rest is a plain rail, unless an effect runs along it.
        let end = busy || trail != nil ? p.x + p.w : min(p.x + p.w, (knob ?? p.x) + 24)
        all.append(CGRect(x: p.x - 16, y: p.cy - 28, width: end - p.x + 32, height: 40))
        if end < p.x + p.w { all.append(CGRect(x: end, y: p.cy - 8, width: p.x + p.w - end + 6, height: 16)) }
      } else {
        let m = busy ? (side: 14.0, top: 22.0, bottom: 12.0) : (side: 3.0, top: 3.0, bottom: 3.0)
        all.append(CGRect(x: p.x - m.side, y: p.y - m.top, width: p.w + 2 * m.side, height: p.h + m.top + m.bottom))
      }
    }
    all += boxes.map { CGRect(x: $0.x - 3, y: $0.y - 3, width: $0.w + 6, height: $0.h + 6) }
    var i = 0
    while i < all.count {
      if let j = all.indices.first(where: { j in
        guard j != i else { return false }
        let u = all[i].union(all[j])
        return u.width * u.height <= all[i].width * all[i].height + all[j].width * all[j].height
      }) { all[i] = all[i].union(all[j]); all.remove(at: j); i = 0 } else { i += 1 }
    }
    return all
  }

  /// Same order as ThemeU in ISAThemeShader.
  func uniforms(size: CGSize, pixelsPerUnit k: Double, into u: inout [Float]) {
    if iron { return armour(size: size, pixelsPerUnit: k, into: &u) }
    let G = fire, o = options, red = still, gr = ISATheme.options(.gr), dd = ISATheme.options(.dd)
    u.removeAll(keepingCapacity: true)
    var t = [[SIMD4<Double>]](repeating: [SIMD4<Double>](repeating: .zero, count: 16), count: 10)
    let idleOn = o["idle"] != 0
    for k in ISAThemeKey.allCases {
      guard let q = place(k) else { continue }
      let i = k.index, s = now[i], c = control(k), kind = Double(q.kind)
      t[0][i] = [q.x, q.y, q.w, q.h]
      t[1][i] = [q.round ? q.w / 2 : q.corner, s.h, s.ff, G ? s.cT : s.gI]
      t[2][i] = [s.ix, s.iy, s.bp, kind]
      t[3][i] = [s.press, s.spin, !G && q.kind != 2 ? (s.fT >= 0 ? s.fT + (red ? 1 : 0) : -1) : s.gp, s.ch]
      t[4][i] = k == .volS ? [muted ? 0 : volume, 0, volumeHold, c.fx == 44 && c.idle ? 1 : 0] : [s.on, s.a0, s.fT >= 0 ? s.sw : G ? 1 : 0, s.dir]
      t[5][i] = [s.aT >= 0 ? Double(s.act) : k == .volS ? Double(c.fx) : 0, s.aT >= 0 ? s.aT : -1, s.side, s.lit]
      if let d = s.cd { t[6][i] = [d.0, d.1, d.2, d.3] }
      t[7][i] = [c.str, c.reach, c.glow, c.smoke]
      t[8][i] = [own(k, 0), own(k, 1), own(k, 2), idleOn && c.idle ? c.idleL : 0]
      if c.colOn { let e = ISAThemePalette.of(c.col).e; t[9][i] = [e.x, e.y, e.z, 1] }
    }
    func put(_ v: SIMD4<Double>) { for j in 0..<4 { u.append(Float(v[j])) } }
    t.forEach { $0.forEach(put) }
    var lit = [0.0, 0, 0, 0]
    for (j, b) in boxes.prefix(4).enumerated() {
      for k in ISAThemeKey.allCases {
        guard let q = place(k), q.x >= b.x - 2, q.x + q.w <= b.x + b.w + 2, q.y >= b.y - 2, q.y + q.h <= b.y + b.h + 2 else { continue }
        let s = now[k.index]
        lit[j] = max(lit[j], s.h * 0.5, s.ff, s.gI * 0.8, s.lit, s.aT >= 0 && s.act >= 10 ? isaClamp(1 - s.aT / 1.4) * 0.6 : 0)
      }
    }
    for j in 0..<4 { put(j < boxes.count ? [boxes[j].x, boxes[j].y, boxes[j].w, boxes[j].h] : .zero) }
    for j in 0..<4 { put(j < boxes.count ? [boxes[j].corner, 0, lit[j], idleOn ? 1 : 0] : .zero) }

    let r = place(.seek) ?? ISAThemePlace(kind: 4, x: -9999, y: -9999, w: 1, h: 1), kx = knob ?? r.x, c = control(.seek), s = now[ISAThemeKey.seek.index], p = palette
    put([r.x, r.cy, r.w, kx])
    put([kx, speed, seekHover, wheel])
    put(trail.map { [$0.vx0, $0.x1, red ? $0.t + 0.5 : $0.t, 1] } ?? .zero)
    put([pointer?.x ?? -999, pointer?.y ?? -999, red ? 0 : dragGlow * dragDir, pointer == nil ? 0 : 1])
    put([gr["style"], gr["inten"], 3 + 11 * gr["height"], gr["region"]])
    put([gr["knob"] != 0 ? 2 : 0, gr["flick"], gr["sw"], gr["idle"] != 0 ? gr["idleI"] : 0])
    put([gr["wisps"], gr["embers"], gr["haze"], G ? 1 : dd["surge"]])
    put([dd["idle"] != 0 ? dd["amount"] : 0, dd["mix"], dd["drift"], dd["runes"]])
    put([o["wind"], o["turb"], G ? gr["black"] : 0, G ? gr["heat"] : 1])
    put([6 + 24 * dd["plume"], dd["fil"], dd["motes"], Double(c.fx)])
    put([p.e.x, p.e.y, p.e.z, p.s])
    put([p.w.x, p.w.y, p.w.z, 0])
    put([p.c.x, p.c.y, p.c.z, 1])
    put([s.aT >= 0 ? Double(c.fx) : -1, s.aT >= 0 ? s.aT : -1, c.str, 0.5 * own(.seek, 0) * c.reach])
    put([c.glow, c.smoke, c.idle && idleOn ? c.idleL : c.idle ? 0.35 : 0, own(.seek, 0)])
    // Doom's greens in the theme's colour: a 3×3 matrix, its columns padded to four.
    if G || p == .doom { put([1, 0, 0, 0]); put([0, 1, 0, 0]); put([0, 0, 1, 0]) }
    else {
      put([p.c.x * 0.2 + 0.1, p.c.y * 0.2 + 0.1, p.c.z * 0.2 + 0.1, 0])
      put([p.c.x * 0.95, p.c.y * 0.95, p.c.z * 0.95, 0])
      put([p.c.x * 0.3 + 0.05, p.c.y * 0.3 + 0.05, p.c.z * 0.3 + 0.05, 0])
    }
    u += [Float(size.width), Float(size.height), Float(k), Float(time.truncatingRemainder(dividingBy: 600)), G ? 0 : 1, red ? 1 : 0, 0, 0]
  }

  /// The same list for Iron Man's own shader, where o1 to o6 and a few fields of the controls mean something else (see im.glsl).
  private func armour(size: CGSize, pixelsPerUnit k: Double, into u: inout [Float]) {
    let o = options, red = still, idleOn = o["idle"] != 0
    u.removeAll(keepingCapacity: true)
    var t = [[SIMD4<Double>]](repeating: [SIMD4<Double>](repeating: .zero, count: 16), count: 10)
    for k in ISAThemeKey.allCases {
      guard let q = place(k) else { continue }
      let i = k.index, s = now[i], c = control(k), rest = idleOn && c.idle ? c.idleL * o["amb"] : 0
      t[0][i] = [q.x, q.y, q.w, q.h]
      t[1][i] = [q.round ? q.w / 2 : q.corner, s.h, q.kind == 2 ? min(3, s.spinV / 11) : 0, rest]
      t[2][i] = [s.ix, s.iy, 0, Double(q.kind)]
      t[3][i] = [s.press, chase.truncatingRemainder(dividingBy: 2 * .pi), k == .play ? c.rheat : 1, s.on]
      if k == .volS { t[4][i] = [muted ? 0 : volume, 0, volumeHold, 0] }
      t[5][i] = [s.aT >= 0 ? Double(s.act) : k == .volS ? Double(c.fx) : 0, s.aT >= 0 ? s.aT : -1, s.side, s.lit]
      if let l = q.label { t[6][i] = l }
      t[7][i] = [c.str, c.reach, c.glow, c.smoke]
      t[8][i] = [own(k, 0), own(k, 1), own(k, 2), rest]
      if c.colOn { let e = ISAThemePalette.of(c.col).e; t[9][i] = [e.x, e.y, e.z, 1] }
    }
    func put(_ v: SIMD4<Double>) { for j in 0..<4 { u.append(Float(v[j])) } }
    t.forEach { $0.forEach(put) }
    var lit = [0.0, 0, 0, 0]
    for (j, b) in boxes.prefix(4).enumerated() {
      for k in ISAThemeKey.allCases {
        guard let q = place(k), q.x >= b.x - 2, q.x + q.w <= b.x + b.w + 2, q.y >= b.y - 2, q.y + q.h <= b.y + b.h + 2 else { continue }
        lit[j] = max(lit[j], now[k.index].h * 0.3, now[k.index].lit * 0.6)
      }
    }
    for j in 0..<4 { put(j < boxes.count ? [boxes[j].x, boxes[j].y, boxes[j].w, boxes[j].h] : .zero) }
    for j in 0..<4 { put(j < boxes.count ? [boxes[j].corner, 0, lit[j], idleOn ? o["amb"] : 0] : .zero) }

    let r = place(.seek) ?? ISAThemePlace(kind: 4, x: -9999, y: -9999, w: 1, h: 1), kx = knob ?? r.x, c = control(.seek), s = now[ISAThemeKey.seek.index], p = palette
    func rgb(_ hex: String) -> SIMD3<Double> {
      let n = (ISABarPalette.hex(hex) ?? .black).usingColorSpace(.sRGB) ?? .black
      return [Double(n.redComponent), Double(n.greenComponent), Double(n.blueComponent)]
    }
    let lac = rgb(o.lacquer), trim = rgb(o.trim)
    put([r.x, r.cy, r.w, kx])
    put([kx, speed, seekHover, wheel])
    put(trail.map { [$0.vx0, $0.x1, red ? $0.t + 0.5 : $0.t, 1] } ?? .zero)
    put([pointer?.x ?? -999, pointer?.y ?? -999, red ? 0 : dragGlow * dragDir, pointer == nil ? 0 : 1])
    put([lac.x, lac.y, lac.z, o["gloss"]])
    put([trim.x, trim.y, trim.z, o["wear"]])
    put([o["out"], o["seam"], o["pulse"], o["move"]])
    put([o["detail"], idleOn ? o["amb"] : 0, o["flake"], idleOn ? o["glint"] : 0])
    put([o["knob"], o["region"], power, runs ? 1 : 0])
    put([red ? 0 : surge, 0, 0, Double(c.fx)])
    put([p.e.x, p.e.y, p.e.z, p.s])
    put([p.w.x, p.w.y, p.w.z, 0])
    put([p.c.x, p.c.y, p.c.z, 1])
    put([s.aT >= 0 ? Double(c.fx) : -1, s.aT >= 0 ? s.aT : -1, c.str, 0.5 * own(.seek, 0) * c.reach])
    put([c.glow, c.smoke, c.idle && idleOn ? c.idleL : c.idle ? 0.35 : 0, own(.seek, 0)])
    put([1, 0, 0, 0]); put([0, 1, 0, 0]); put([0, 0, 1, 0])
    u += [Float(size.width), Float(size.height), Float(k), Float(time.truncatingRemainder(dividingBy: 600)), 2, red ? 1 : 0, 0, 0]
  }
}
