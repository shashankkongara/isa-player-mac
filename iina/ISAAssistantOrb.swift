//
//  ISAAssistantOrb.swift
//  ISA Player
//
//  Isa's orb (Beta): a glass sphere with ribbons of light flowing through it, drawn on the GPU by a
//  small Metal shader (no images). The ribbons are three curved sheets of light, integrated through
//  the sphere's depth so they read as volume; a fresnel rim, a soft highlight and a halo finish it.
//  ISA Player's colours: coral, magenta and violet, turning to blue and cyan while Isa thinks.
//
//  States: idle (slow drift, breathing), listening (driven by the microphone level), thinking (faster,
//  cooler swirl), answering (pulsing), error (brief grey). Every value eases toward its target, so
//  changes of state are never abrupt. Draws only while visible in a window.
//

import Cocoa
import Metal
import QuartzCore

final class ISAAssistantOrb: NSView {
  enum State: String { case idle, listening, thinking, answering, error }

  var state: State = .idle {
    didSet {
      guard state != oldValue else { return }
      if state == .error { errorUntil = CACurrentMediaTime() + 1.4 }
    }
  }
  var onClick: (() -> Void)?
  /// Extra light for a moment (the opening bloom), 0…1, decays by itself.
  func burst(_ amount: Float = 1) { burstValue = max(burstValue, amount) }

  /// Microphone level 0…1 (listening).
  func setLevel(_ level: Float) { targetLevel = max(0, min(1, level)) }

  // Rendering.
  private let metalLayer = CAMetalLayer()
  private static let device = MTLCreateSystemDefaultDevice()
  private static var pipeline: MTLRenderPipelineState?
  private static var commandQueue: MTLCommandQueue?
  private var displayLinkObject: AnyObject?
  private var timer: Timer?
  private var lastFrame = CACurrentMediaTime()
  private let startTime = CACurrentMediaTime()

  // Eased values.
  private var time: Float = 0
  private var spin: Float = 0
  private var targetLevel: Float = 0
  private var level: Float = 0
  private var speed: Float = 0.32
  private var energy: Float = 0.32
  private var cool: Float = 0
  private var sat: Float = 1
  private var bright: Float = 0.88
  private var burstValue: Float = 0
  private var errorUntil: CFTimeInterval = 0
  private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  /// Average GPU time per frame (ms) and frames drawn, for the performance check.
  private(set) var gpuMilliseconds: Double = 0
  private(set) var framesDrawn = 0

  /// How far the halo reaches beyond the sphere, as a fraction of its diameter.
  static let haloFraction: CGFloat = 0.42

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.masksToBounds = false
    metalLayer.device = ISAAssistantOrb.device
    metalLayer.pixelFormat = .bgra8Unorm
    // SDR only: never uses an HDR display's extra brightness, so it can't glare over a dark film.
    metalLayer.wantsExtendedDynamicRangeContent = false
    metalLayer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
    metalLayer.framebufferOnly = true
    metalLayer.isOpaque = false
    metalLayer.backgroundColor = NSColor.clear.cgColor
    layer?.addSublayer(metalLayer)
    setAccessibilityRole(.button)
    setAccessibilityLabel("Talk to Isa")
    ISAAssistantOrb.buildPipeline()
  }

  required init?(coder: NSCoder) { fatalError() }

  /// Test hook: sizes of the view, its GPU layer and the drawable.
  var debugGeometry: String {
    let t = layer?.transform ?? CATransform3DIdentity
    return "view=\(frame.size) layerBounds=\(layer?.bounds.size ?? .zero) anchor=\(layer?.anchorPoint ?? .zero) scaleXY=\(t.m11),\(t.m22) metal=\(metalLayer.frame.size) drawable=\(metalLayer.drawableSize)"
  }

  override func layout() {
    super.layout()
    let pad = bounds.width * ISAAssistantOrb.haloFraction
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    metalLayer.frame = bounds.insetBy(dx: -pad, dy: -pad)
    let scale = window?.backingScaleFactor ?? 2
    metalLayer.contentsScale = scale
    metalLayer.drawableSize = CGSize(width: max(1, metalLayer.frame.width * scale), height: max(1, metalLayer.frame.height * scale))
    CATransaction.commit()
    updateRunning()
  }

  // MARK: Running only while visible

  override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); updateRunning() }
  override func viewDidHide() { super.viewDidHide(); updateRunning() }
  override func viewDidUnhide() { super.viewDidUnhide(); updateRunning() }

  private var running: Bool { displayLinkObject != nil || timer != nil }

  private func updateRunning() {
    let visible = window != nil && !isHiddenOrHasHiddenAncestor && bounds.width > 0
    if visible && !running { startLoop() } else if !visible && running { stopLoop() }
  }

  private func startLoop() {
    lastFrame = CACurrentMediaTime()
    if #available(macOS 14.0, *) {
      let link = displayLink(target: self, selector: #selector(tick))
      link.add(to: .main, forMode: .common)
      displayLinkObject = link
    } else {
      let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }
      RunLoop.main.add(t, forMode: .common)
      timer = t
    }
  }

  private func stopLoop() {
    if #available(macOS 14.0, *), let link = displayLinkObject as? CADisplayLink { link.invalidate() }
    displayLinkObject = nil
    timer?.invalidate()
    timer = nil
  }

  // MARK: Animation

  @objc private func tick() {
    guard !isHiddenOrHasHiddenAncestor, window != nil else { stopLoop(); return }
    let now = CACurrentMediaTime()
    let dt = Float(min(0.1, now - lastFrame))
    lastFrame = now
    step(dt, now: now)
    draw()
  }

  private func approach(_ value: inout Float, _ target: Float, _ rate: Float, _ dt: Float) {
    value += (target - value) * (1 - exp(-rate * dt))
  }

  private func step(_ dt: Float, now: CFTimeInterval) {
    if state == .error && now > errorUntil { state = .idle }
    let calm: Float = reduceMotion ? 0.35 : 1
    var tSpeed: Float = 0.32, tEnergy: Float = 0.32, tCool: Float = 0, tSat: Float = 1, tBright: Float = 0.84
    switch state {
    case .idle: break
    case .listening:
      tSpeed = 0.55 + level * 0.9; tEnergy = 0.45 + level * 1.1; tBright = 1.0 + level * 0.35
    case .thinking:
      tSpeed = 1.5; tEnergy = 0.7; tCool = 1; tBright = 1.0
    case .answering:
      tSpeed = 0.85; tEnergy = 0.62 + 0.18 * sin(Float(now) * 5.5); tCool = 0.25; tBright = 1.04
    case .error:
      tSpeed = 0.2; tEnergy = 0.2; tSat = 0.12; tBright = 0.55
    }
    approach(&level, state == .listening ? targetLevel : 0, 14, dt)
    approach(&speed, tSpeed * calm, 3, dt)
    approach(&energy, tEnergy, 4, dt)
    approach(&cool, tCool, 2.5, dt)
    approach(&sat, tSat, 5, dt)
    approach(&bright, tBright, 4, dt)
    burstValue = max(0, burstValue - dt * 1.6)
    let k = 1 - exp(-0.9 * dt)
    for i in palette.indices { palette[i] += (target[i] - palette[i]) * k }
    time += dt * max(0.15, speed)
    spin += dt * speed * 0.6
  }

  private struct Uniforms {
    var time: Float
    var spin: Float
    var level: Float
    var energy: Float
    var cool: Float
    var sat: Float
    var bright: Float
    var radius: Float
    var breathe: Float
    var burst: Float
    var glow: Float
    var w1: SIMD4<Float>, w2: SIMD4<Float>, w3: SIMD4<Float>   // colours at rest
    var k1: SIMD4<Float>, k2: SIMD4<Float>, k3: SIMD4<Float>   // colours while thinking
  }

  /// Colour themes for the orb (Isa's settings → Appearance).
  enum Theme: Int, CaseIterable {
    case isa, ocean, aurora, sunset, scene
    var title: String { ["ISA", "Ocean", "Aurora", "Sunset", "Match the scene"][rawValue] }
    /// Six colours: three at rest, three while thinking.
    var colours: [SIMD4<Float>] {
      func c(_ r: Float, _ g: Float, _ b: Float) -> SIMD4<Float> { SIMD4(r, g, b, 1) }
      switch self {
      case .isa, .scene: return [c(1.00, 0.42, 0.28), c(1.00, 0.20, 0.58), c(0.50, 0.30, 1.00),
                            c(0.22, 0.52, 1.00), c(0.30, 0.92, 1.00), c(0.55, 0.38, 1.00)]
      case .ocean:  return [c(0.10, 0.80, 0.85), c(0.20, 0.50, 1.00), c(0.42, 0.32, 1.00),
                            c(0.75, 0.40, 1.00), c(1.00, 0.45, 0.80), c(0.45, 0.35, 1.00)]
      case .aurora: return [c(0.30, 1.00, 0.62), c(0.15, 0.80, 1.00), c(0.62, 0.36, 1.00),
                            c(0.25, 0.50, 1.00), c(0.55, 0.90, 1.00), c(0.70, 0.45, 1.00)]
      case .sunset: return [c(1.00, 0.66, 0.24), c(1.00, 0.34, 0.42), c(0.68, 0.24, 0.78),
                            c(0.25, 0.55, 1.00), c(0.40, 0.90, 1.00), c(0.60, 0.40, 1.00)]
      }
    }
  }
  /// Halo strength (Settings → Appearance → Glow): subtle, normal, strong.
  var glow: Float = 0.55
  static func glow(forSetting i: Int) -> Float { [0.55, 0.8, 1.05][min(2, max(0, i))] }

  var theme: Theme = .isa { didSet { if theme != .scene { target = theme.colours } } }
  /// Colours drawn now, easing toward `target` (slowly, so a cut in the film never flickers).
  private var palette = Theme.isa.colours
  private var target = Theme.isa.colours
  /// "Match the scene": three colours from the picture (nil: the picture is too dark/grey → ISA).
  func setSceneColours(_ colours: [SIMD4<Float>]?) {
    guard theme == .scene else { return }
    let base = Theme.isa.colours
    target = (colours?.count ?? 0) >= 3 ? Array(colours!.prefix(3)) + base[3...5] : base
  }

  private func draw() {
    guard let pipeline = ISAAssistantOrb.pipeline, let queue = ISAAssistantOrb.commandQueue,
          metalLayer.drawableSize.width > 1, let drawable = metalLayer.nextDrawable() else { return }
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = drawable.texture
    pass.colorAttachments[0].loadAction = .clear
    pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
    pass.colorAttachments[0].storeAction = .store
    guard let buffer = queue.makeCommandBuffer(), let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
    let breathe: Float = state == .idle && !reduceMotion ? 0.018 * sin(Float(CACurrentMediaTime() - startTime) * 2.3) : 0
    var u = Uniforms(time: time, spin: spin, level: level, energy: energy, cool: cool, sat: sat, bright: bright,
                     radius: Float(1 / (1 + 2 * ISAAssistantOrb.haloFraction)) * (1 + level * 0.07 + breathe + burstValue * 0.05),
                     breathe: breathe, burst: burstValue, glow: glow, w1: palette[0], w2: palette[1], w3: palette[2],
                     k1: palette[3], k2: palette[4], k3: palette[5])
    encoder.setRenderPipelineState(pipeline)
    encoder.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
    encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    encoder.endEncoding()
    buffer.addCompletedHandler { [weak self] b in
      let ms = (b.gpuEndTime - b.gpuStartTime) * 1000
      DispatchQueue.main.async {
        guard let self else { return }
        self.gpuMilliseconds = self.framesDrawn < 3 ? ms : self.gpuMilliseconds * 0.95 + ms * 0.05
      }
    }
    buffer.present(drawable)
    buffer.commit()
    framesDrawn += 1
  }

  // MARK: Clicks

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) {}
  override func mouseUp(with event: NSEvent) {
    let p = convert(event.locationInWindow, from: nil)
    if hypot(p.x - bounds.midX, p.y - bounds.midY) <= bounds.width / 2 + 4 { onClick?() }
  }
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard !isHidden, let superview else { return nil }
    let p = convert(point, from: superview)
    return hypot(p.x - bounds.midX, p.y - bounds.midY) <= bounds.width / 2 + 4 ? self : nil
  }
  override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }

  // MARK: Shader

  private static func buildPipeline() {
    guard pipeline == nil, let device else { return }
    do {
      let library = try device.makeLibrary(source: shaderSource, options: nil)
      let d = MTLRenderPipelineDescriptor()
      d.vertexFunction = library.makeFunction(name: "isaOrbVertex")
      d.fragmentFunction = library.makeFunction(name: "isaOrbFragment")
      d.colorAttachments[0].pixelFormat = .bgra8Unorm
      // Premultiplied alpha.
      d.colorAttachments[0].isBlendingEnabled = true
      d.colorAttachments[0].sourceRGBBlendFactor = .one
      d.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
      d.colorAttachments[0].sourceAlphaBlendFactor = .one
      d.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
      pipeline = try device.makeRenderPipelineState(descriptor: d)
      commandQueue = device.makeCommandQueue()
    } catch {
      NSLog("ISA orb shader: \(error)")
    }
  }

  private static let shaderSource = """
  #include <metal_stdlib>
  using namespace metal;

  struct VOut { float4 pos [[position]]; float2 uv; };

  vertex VOut isaOrbVertex(uint vid [[vertex_id]]) {
    float2 p[4] = { float2(-1, -1), float2(1, -1), float2(-1, 1), float2(1, 1) };
    VOut o;
    o.pos = float4(p[vid], 0, 1);
    o.uv = p[vid];
    return o;
  }

  struct U { float time, spin, level, energy, cool, sat, bright, radius, breathe, burst, glow; float4 w1, w2, w3, k1, k2, k3; };

  static float3 rotY(float3 p, float a) { float c = cos(a), s = sin(a); return float3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z); }
  static float3 rotX(float3 p, float a) { float c = cos(a), s = sin(a); return float3(p.x, c * p.y - s * p.z, s * p.y + c * p.z); }

  static float hash3(float3 p) {
    p = fract(p * 0.3183099 + 0.1);
    p *= 17.0;
    return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
  }
  static float noise3(float3 x) {
    float3 i = floor(x), f = fract(x);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(hash3(i + float3(0,0,0)), hash3(i + float3(1,0,0)), f.x),
                   mix(hash3(i + float3(0,1,0)), hash3(i + float3(1,1,0)), f.x), f.y),
               mix(mix(hash3(i + float3(0,0,1)), hash3(i + float3(1,0,1)), f.x),
                   mix(hash3(i + float3(0,1,1)), hash3(i + float3(1,1,1)), f.x), f.y), f.z);
  }

  // One stream of light: a soft, curved sheet through the sphere, gently bent by slow waves.
  static float ribbon(float3 q, float3 axis, float phase, float t, float amp, float width) {
    float bend = sin(q.x * 1.7 + t * 0.9 + phase) * 0.30 + sin(q.y * 2.3 - t * 0.7 + phase * 1.7) * 0.20
               + sin(q.z * 2.9 + t * 1.3 + phase * 0.6) * 0.10;
    bend += (noise3(q * 1.4 + float3(t * 0.22, phase, -t * 0.15)) - 0.5) * 0.25;
    float d = dot(q, axis) - bend * amp;
    return exp(-d * d / (width * width));
  }

  fragment float4 isaOrbFragment(VOut in [[stage_in]], constant U &u [[buffer(0)]]) {
    float2 p = in.uv / u.radius;
    float r = length(p);
    float t = u.time;

    // Palette: ISA coral, magenta and violet; blue and cyan while thinking.
    float3 c1 = mix(u.w1.rgb, u.k1.rgb, u.cool);
    float3 c2 = mix(u.w2.rgb, u.k2.rgb, u.cool);
    float3 c3 = mix(u.w3.rgb, u.k3.rgb, u.cool);

    float3 col = float3(0.0);
    float alpha = 0.0;

    if (r < 1.0) {
      float z = sqrt(max(0.0, 1.0 - r * r));
      float3 n = float3(p, z);
      // A touch of refraction: the inside is seen slightly magnified through the glass.
      float2 pr = p * (0.86 + 0.14 * z);

      float amp = 0.55 + u.energy * 1.1;
      float width = 0.12 + 0.05 * u.energy + 0.08 * u.level;
      float3 inner = float3(0.0);
      const int STEPS = 8;
      for (int k = 0; k < STEPS; k++) {
        float fz = (float(k) + 0.5) / float(STEPS);
        float depth = z - 2.0 * z * fz;
        float3 q = rotX(rotY(float3(pr, depth), u.spin), 0.35 * sin(u.spin * 0.7));
        float a = ribbon(q, normalize(float3(0.20, 1.0, 0.15)), 0.0, t, amp, width);
        float b = ribbon(q, normalize(float3(1.0, 0.25, -0.30)), 2.1, t * 1.13, amp, width * 0.9);
        float c = ribbon(q, normalize(float3(-0.35, 0.45, 1.0)), 4.2, t * 0.91, amp, width * 1.1);
        // Where streams cross, the light runs hot toward white.
        float cross = a * b + b * c + c * a;
        float w = 1.0 - 0.5 * fz;
        inner += (a * c1 + b * c2 + c * c3 + cross * float3(1.0, 0.92, 0.95) * 0.8) * w;
        // Soft coloured haze filling the glass.
        float haze = noise3(q * 1.1 + float3(0.0, t * 0.18, t * 0.1));
        inner += mix(c3, c2, haze) * 0.035 * w;
      }
      inner *= (0.55 + 0.45 * u.energy) * 1.45 / float(STEPS);

      // Glowing core, deeper colour toward the edge.
      float core = exp(-r * r * 2.2) * (0.25 + 0.35 * u.energy + 0.5 * u.level);
      float3 coreCol = mix(c3, c2, 0.5 + 0.5 * sin(t * 0.5)) * core;
      float3 body = mix(float3(0.10, 0.05, 0.16), float3(0.03, 0.02, 0.06), r * r);

      // Glass: fresnel rim, a broad soft gloss band at the top, a sharp highlight, light caught
      // along the bottom edge.
      float fres = pow(1.0 - z, 2.4);
      float3 rim = mix(c2, c3, 0.5 + 0.5 * p.y) * fres * (0.8 + 0.8 * u.level);
      float3 L = normalize(float3(-0.42, 0.66, 0.62));
      float ndl = max(dot(n, L), 0.0);
      float spec = pow(ndl, 60.0) * 0.9;
      float band = smoothstep(0.35, 0.95, p.y + 0.25 * p.x * p.x) * smoothstep(1.0, 0.70, r) * 0.08;
      float caustic = smoothstep(0.80, 0.98, r) * smoothstep(-0.2, -0.8, p.y) * 0.35;
      float3 causticCol = mix(c1, c2, 0.5 + 0.5 * p.x) * caustic;

      col = body + inner + coreCol + rim + causticCol + float3(spec + band);
      col *= u.bright * (1.0 + u.burst * 0.6);
      col = 1.0 - exp(-col * 1.15);
      alpha = smoothstep(1.0, 0.985, r);
      col *= alpha;
    }

    // Halo outside the glass, softly coloured and turning.
    float halo = exp(-max(r - 1.0, 0.0) * 4.2) * smoothstep(0.90, 1.02, r);
    float ang = atan2(p.y, p.x);
    float3 hc = mix(c1, c3, 0.5 + 0.5 * sin(ang * 2.0 + t * 0.9)) * 0.7 + c2 * 0.3 * (0.5 + 0.5 * sin(ang * 3.0 - t * 1.3));
    float hs = halo * (0.22 + 0.26 * u.energy + 0.55 * u.level + 0.5 * u.burst) * u.bright * u.glow;
    col += hc * hs * (1.0 - alpha);
    alpha = alpha + hs * 0.85 * (1.0 - alpha);

    float g = dot(col, float3(0.299, 0.587, 0.114));
    col = mix(float3(g), col, u.sat);
    return float4(col, min(alpha, 1.0));
  }
  """
}

// MARK: - Scene colours

/// "Match the scene": every 2 s, a tiny key frame (64 px wide) from Isa's own preview engine (a
/// separate decoder; the main picture is never read back), reduced to its three strongest colours.
final class ISASceneColours {
  private var renderer: ISAPreviewRenderer?
  private var busy = false
  private var timer: Timer?
  private var lastTime = -100.0
  var onColours: (([SIMD4<Float>]?) -> Void)?

  func start(player: PlayerCore) {
    stop()
    timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self, weak player] _ in
      guard let self, let player else { return }
      self.sample(player)
    }
    sample(player)
  }

  func stop() {
    timer?.invalidate()
    timer = nil
    if let r = renderer { r.queue.async { r.shutdown() } }
    renderer = nil
    lastTime = -100
  }

  private func sample(_ player: PlayerCore) {
    guard !busy, let url = player.info.currentURL, url.isFileURL, player.info.vid != 0 else { return }
    let time = player.info.videoPosition?.second ?? 0
    if abs(time - lastTime) < 0.5 { return }   // paused: the picture hasn't changed
    lastTime = time
    if renderer?.path != url.path {
      if let r = renderer { r.queue.async { r.shutdown() } }
      renderer = ISAPreviewRenderer(path: url.path, width: 64)
    }
    guard let r = renderer else { return }
    busy = true
    r.queue.async { [weak self] in
      let colours = r.grab(at: time, timeout: 4).flatMap { ISASceneColours.palette(of: $0.image) } ?? nil
      DispatchQueue.main.async {
        self?.busy = false
        self?.onColours?(colours)
      }
    }
  }

  /// The three most present vivid hues, lifted so the orb stays luminous; nil for a near-black,
  /// near-white or grey picture.
  static func palette(of image: CGImage) -> [SIMD4<Float>]?? {
    let w = 32, h = 18
    var px = [UInt8](repeating: 0, count: w * h * 4)
    guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    ctx.interpolationQuality = .medium
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    let bins = 12
    var weight = [Float](repeating: 0, count: bins)
    var sum = [SIMD3<Float>](repeating: .zero, count: bins)
    var total: Float = 0
    for i in 0..<(w * h) {
      let c = NSColor(srgbRed: CGFloat(px[4 * i]) / 255, green: CGFloat(px[4 * i + 1]) / 255, blue: CGFloat(px[4 * i + 2]) / 255, alpha: 1)
      var hue: CGFloat = 0, sat: CGFloat = 0, bri: CGFloat = 0, a: CGFloat = 0
      c.getHue(&hue, saturation: &sat, brightness: &bri, alpha: &a)
      let wgt = Float(sat * sat * bri)
      guard wgt > 0.02 else { continue }
      let b = min(bins - 1, Int(hue * CGFloat(bins)))
      weight[b] += wgt
      sum[b] += SIMD3(Float(hue), Float(sat), Float(bri)) * wgt
      total += wgt
    }
    guard total > Float(w * h) * 0.03 else { return .some(nil) }
    let top = weight.indices.sorted { weight[$0] > weight[$1] }.filter { weight[$0] > 0 }.prefix(3)
    var colours: [SIMD4<Float>] = top.map { b in
      let m = sum[b] / weight[b]
      let c = NSColor(hue: CGFloat(m.x), saturation: CGFloat(max(m.y, 0.7)), brightness: CGFloat(max(m.z, 0.92)), alpha: 1)
        .usingColorSpace(.sRGB)!
      return SIMD4(Float(c.redComponent), Float(c.greenComponent), Float(c.blueComponent), 1)
    }
    // One strong hue: make companions by turning it a little each way.
    while colours.count < 3, let first = colours.first {
      let c = NSColor(srgbRed: CGFloat(first.x), green: CGFloat(first.y), blue: CGFloat(first.z), alpha: 1)
      let shift: CGFloat = colours.count == 1 ? 0.07 : -0.08
      let n = NSColor(hue: (c.hueComponent + shift + 1).truncatingRemainder(dividingBy: 1), saturation: c.saturationComponent,
                      brightness: c.brightnessComponent, alpha: 1).usingColorSpace(.sRGB)!
      colours.append(SIMD4(Float(n.redComponent), Float(n.greenComponent), Float(n.blueComponent), 1))
    }
    return .some(colours)
  }
}
