//
//  ISAThemeView.swift
//  ISA Player
//
//  Shows a character theme under the bar's labels: one see-through GPU picture the size of the bar, never
//  the film's. The film is not read, copied or blurred. Runs only while the bar is visible: 60 pictures a second
//  while something happens, 30 at rest, none when nothing moves.
//

import Cocoa
import Metal
import QuartzCore

final class ISAThemeView: NSView {
  let engine: ISAThemeEngine
  /// Points per design unit.
  private(set) var unit: CGFloat = 1
  /// Chapters, 0…1.
  var ticks: [Double] = [] { didSet { if ticks != oldValue { refresh() } } }
  /// Small pictures in Settings: drawn once, not moving.
  var frozen = false { didSet { if frozen != oldValue { updateRunning() } } }
  /// Before each picture: what the bar is doing.
  var beforeStep: (() -> Void)?
  /// After each picture: the labels follow the heat.
  var onStep: (() -> Void)?

  private let metal = CAMetalLayer()
  private static let device = MTLCreateSystemDefaultDevice()
  private static let queue = device?.makeCommandQueue()
  /// The whole picture at once; for large screens: smoke and glow alone, that picture under the drawn layer, one control's area.
  private struct Programs { let whole, softly, over, area: MTLRenderPipelineState }
  /// Iron Man (true) has a shader of its own, compiled when the theme is first used.
  private static var programs: [Bool: Programs] = [:]
  private static var building: Set<Bool> = []
  /// The screen's own clock on macOS 14 and later, a timer before that.
  private var link: AnyObject?
  private var last: CFTimeInterval = 0

  /// Memory shared by Core Graphics and the GPU; three, so a picture being shown is never written to.
  private final class Page { let canvas: ISAThemeCanvas; let texture: MTLTexture; var busy = false; init(_ c: ISAThemeCanvas, _ t: MTLTexture) { canvas = c; texture = t } }
  /// Everything made for one size. `pages` belongs to the main thread, `under` to the drawing.
  private final class Surface { let pixels: CGSize, full: CGFloat; var pages: [Page] = [], under: MTLTexture?; init(_ p: CGSize, _ f: CGFloat) { pixels = p; full = f } }
  private var surface = Surface(.zero, 2)
  private var pixels = CGSize.zero
  private var scale: CGFloat = 2
  /// Draws away from the main thread, so clicks, menus and the film's own window never wait for a picture, nor a picture for them.
  private let drawing = DispatchQueue(label: "com.isaplayer.theme", qos: .userInteractive)

  /// For the performance check: average GPU and main-thread time of a picture (ms), pictures drawn.
  private(set) var gpuTime = 0.0, cpuTime = 0.0, drawn = 0

  /// For the smoothness check (`isa-ui themetrace`): one line per tick of the screen: time, time since the last, where the knob is and should be,
  /// main-thread time (ms), whether a picture was drawn, how often the drawing surface was made anew.
  var trace: [String]?
  private var remade = 0

  /// Pixels per design unit. A bar drawn with more than `single` of them would cost GPU time the film needs, so
  /// its smoke and glow are drawn with `soft` and only the controls, their flames and the timeline at full sharpness.
  private static let single: CGFloat = 2.1, soft: CGFloat = 1.5
  /// Design units shown above the timeline (flames, smoke) and around the bar.
  static let above: Double = 64, around: Double = 44

  init(_ o: ISAThemeOptions) {
    engine = ISAThemeEngine(o)
    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    metal.device = Self.device
    metal.pixelFormat = .bgra8Unorm
    metal.wantsExtendedDynamicRangeContent = false
    metal.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
    metal.framebufferOnly = false
    metal.isOpaque = false
    metal.backgroundColor = NSColor.clear.cgColor
    metal.actions = ["bounds": NSNull(), "position": NSNull(), "contents": NSNull()]
    layer?.addSublayer(metal)
    engine.still = ISATheme.still
    Self.build(o.character) { [weak self] in self?.refresh() }
  }

  required init?(coder: NSCoder) { fatalError() }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Compiled once, off the main thread; the first pictures wait for it.
  private static var waiting: [Bool: [() -> Void]] = [:]
  static func build(_ c: ISACharacter = .gr, _ done: @escaping () -> Void) {
    let iron = c == .im
    if programs[iron] != nil { return done() }
    waiting[iron, default: []].append(done)
    guard !building.contains(iron), let device else { return }
    building.insert(iron)
    DispatchQueue.global(qos: .userInitiated).async {
      var made: [MTLRenderPipelineState] = []
      do {
        let lib = try device.makeLibrary(source: iron ? ISAThemeShader.iron : ISAThemeShader.source, options: nil)
        let d = MTLRenderPipelineDescriptor()
        d.colorAttachments[0].pixelFormat = .bgra8Unorm
        for (v, f) in [("themeVertex", "themeFragment"), ("themeVertex", "themeSoft"), ("themeVertex", "themeOver"), ("themeArea", "themeFragment")] {
          d.vertexFunction = lib.makeFunction(name: v)
          d.fragmentFunction = lib.makeFunction(name: f)
          made.append(try device.makeRenderPipelineState(descriptor: d))
        }
      } catch { NSLog("ISA theme: %@", "\(error)") }
      DispatchQueue.main.async { 
        if made.count == 4 { programs[iron] = Programs(whole: made[0], softly: made[1], over: made[2], area: made[3]) }
        waiting.removeValue(forKey: iron)?.forEach { $0() }
      }
    }
  }

  // MARK: Size

  func set(unit u: CGFloat) { if u != unit { unit = u; surface = Surface(.zero, 2); needsLayout = true } }

  override func layout() {
    super.layout()
    guard bounds.width > 4, bounds.height > 4 else { return }
    let s = window?.backingScaleFactor ?? 2
    let size = CGSize(width: ceil(bounds.width * s), height: ceil(bounds.height * s))
    metal.frame = bounds
    metal.contentsScale = s
    if size != pixels || s != scale || surface.full != s * unit {
      pixels = size
      scale = s
      metal.drawableSize = size
      remade += 1
      surface = Surface(size, s * unit)
    }
    refresh()
    updateRunning()
  }

  private func page() -> Page? {
    if let p = surface.pages.first(where: { !$0.busy }) { return p }
    guard surface.pages.count < 3, let device = Self.device else { return nil }
    let w = Int(surface.pixels.width), h = Int(surface.pixels.height)
    let align = device.minimumLinearTextureAlignment(for: .bgra8Unorm), row = (w * 4 + align - 1) / align * align
    guard w > 0, h > 0, let b = device.makeBuffer(length: row * h, options: .storageModeShared) else { return nil }
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
    d.storageMode = .shared
    d.usage = .shaderRead
    guard let t = b.makeTexture(descriptor: d, offset: 0, bytesPerRow: row),
          let c = ISAThemeCanvas(memory: b.contents(), width: w, height: h, rowBytes: row, scale: Double(surface.full)) else { return nil }
    let p = Page(c, t)
    surface.pages.append(p)
    return p
  }

  // MARK: Running

  override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); needsLayout = true; updateRunning() }
  override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); needsLayout = true }
  override func viewDidHide() { super.viewDidHide(); updateRunning() }
  override func viewDidUnhide() { super.viewDidUnhide(); updateRunning() }

  /// The bar fades by its opacity: the owner says when it is gone.
  var shown = true { didSet { if shown != oldValue { updateRunning() } } }

  private func updateRunning() {
    let run = window != nil && !isHiddenOrHasHiddenAncestor && shown && !frozen && bounds.width > 4
    if run, link == nil {
      last = 0
      if #available(macOS 14.0, *) {
        let l = displayLink(target: self, selector: #selector(tick))
        l.add(to: .main, forMode: .common)
        link = l
      } else {
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        link = t
      }
      rate = 0
      pace(30)
    } else if !run, let l = link {
      if #available(macOS 14.0, *), let l = l as? CADisplayLink { l.invalidate() }
      (l as? Timer)?.invalidate()
      link = nil
    }
  }

  private var rate: Float = 0
  private func pace(_ r: Float) {
    guard r != rate else { return }
    rate = r
    if #available(macOS 14.0, *), let link = link as? CADisplayLink { link.preferredFrameRateRange = CAFrameRateRange(minimum: r, maximum: r, preferred: r) }
  }

  /// Something changed: draw again even when nothing moves.
  private var stale = true
  func refresh() {
    stale = true
    if frozen || (link == nil && window != nil) { DispatchQueue.main.async { [weak self] in guard let self, self.stale, self.link == nil else { return }; self.engine.step(1.0 / 60); self.draw() } }
  }

  @objc private func tick() {
    let now = CACurrentMediaTime(), dt = last == 0 ? 1.0 / 60 : min(0.05, max(0, now - last)), gap = now - last, before = drawn, asked = attempts
    last = now
    defer {
      if trace != nil {
        let r = engine.place(.seek), knob = r.map { ((engine.knob ?? $0.x) - $0.x) / $0.w } ?? 0
        trace?.append(String(format: "%.4f %.1f %.5f %.5f %.2f %d %d %d", now, gap * 1000, knob, engine.position, (CACurrentMediaTime() - now) * 1000, attempts - asked, remade, before))
      }
    }
    beforeStep?()
    if engine.quiet, !stale { pace(30); engine.step(dt); return }
    pace(engine.calm ? 30 : 60)
    engine.step(dt)
    onStep?()
    draw()
  }

  /// Let `seconds` pass without showing it (tests and still pictures).
  func advance(_ seconds: Double) {
    var t = 0.0
    while t < seconds {
      engine.step(1.0 / 60)
      t += 1.0 / 60
    }
    onStep?()
    refresh()
  }

  private var attempts = 0
  /// One picture: a copy of this moment and what the shader needs to know about it.
  private struct Shot { let engine: ISAThemeEngine, ticks: [Double], uniforms: [Float], few: [Float], areas: [SIMD4<Float>] }
  private func shot() -> Shot {
    let f = surface.full, size = CGSize(width: surface.pixels.width / f, height: surface.pixels.height / f)
    var all: [Float] = [], few: [Float] = [], areas: [SIMD4<Float>] = []
    engine.uniforms(size: size, pixelsPerUnit: Double(f), into: &all)
    if f > Self.single {
      engine.uniforms(size: size, pixelsPerUnit: Double(Self.soft), into: &few)
      areas = engine.sharpAreas().map { r in
        let r = r.intersection(CGRect(origin: .zero, size: size))
        return r.isNull ? .zero : SIMD4(Float(r.minX / size.width), Float(r.minY / size.height), Float(r.width / size.width), Float(r.height / size.height))
      }
    }
    return Shot(engine: ISAThemeEngine(copy: engine), ticks: ticks, uniforms: all, few: few, areas: areas)
  }

  private func draw() {
    // Two at a time are enough: a third would only show later.
    // Another character with a shader that isn't there yet: the picture follows when it is.
    guard let programs = Self.programs[engine.iron] else {
      if !Self.building.contains(engine.iron) { Self.build(engine.options.character) { [weak self] in self?.refresh() } }
      return
    }
    guard let queue = Self.queue, surface.pixels.width > 4, surface.pages.filter(\.busy).count < 2, let p = page() else { return }
    let on = surface, shot = shot(), metal = metal
    p.busy = true
    stale = false
    attempts += 1
    drawing.async { [weak self] in
      let began = CACurrentMediaTime()
      p.canvas.draw(shot.engine, ticks: shot.ticks)
      let spent = (CACurrentMediaTime() - began) * 1000
      // Another size by now: that picture is already on its way.
      guard let target = metal.nextDrawable(), target.texture.width == Int(on.pixels.width), target.texture.height == Int(on.pixels.height),
            let buffer = queue.makeCommandBuffer() else {
        DispatchQueue.main.async { p.busy = false; self?.stale = true }
        return
      }
      Self.encode(programs, buffer, shot, on, p, target.texture)
      buffer.addCompletedHandler { b in
        let ms = (b.gpuEndTime - b.gpuStartTime) * 1000
        DispatchQueue.main.async {
          p.busy = false
          guard let self else { return }
          self.drawn += 1
          let n = min(60, Double(self.drawn))
          self.gpuTime += (ms - self.gpuTime) / n
          self.cpuTime += (spent - self.cpuTime) / n
        }
      }
      buffer.present(target)
      buffer.commit()
    }
  }

  private static func encode(_ programs: Programs, _ buffer: MTLCommandBuffer, _ shot: Shot, _ on: Surface, _ p: Page, _ target: MTLTexture) {
    func pass(_ t: MTLTexture, _ body: (MTLRenderCommandEncoder) -> Void) {
      let pass = MTLRenderPassDescriptor()
      pass.colorAttachments[0].texture = t
      pass.colorAttachments[0].loadAction = .dontCare
      pass.colorAttachments[0].storeAction = .store
      guard let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
      body(e)
      e.endEncoding()
    }
    func send(_ u: [Float], _ e: MTLRenderCommandEncoder) { u.withUnsafeBytes { e.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0) } }
    guard !shot.few.isEmpty, let under = softTexture(on) else {
      pass(target) { e in
        e.setRenderPipelineState(programs.whole)
        send(shot.uniforms, e)
        e.setFragmentTexture(p.texture, index: 0)
        e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
      }
      return
    }
    pass(under) { e in
      e.setRenderPipelineState(programs.softly)
      send(shot.few, e)
      e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    }
    pass(target) { e in
      var s = SIMD2<Float>(Float(target.width), Float(target.height))
      e.setRenderPipelineState(programs.over)
      e.setFragmentBytes(&s, length: 8, index: 0)
      e.setFragmentTexture(p.texture, index: 0)
      e.setFragmentTexture(under, index: 1)
      e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
      guard !shot.areas.isEmpty else { return }
      e.setRenderPipelineState(programs.area)
      shot.areas.withUnsafeBytes { e.setVertexBytes($0.baseAddress!, length: $0.count, index: 0) }
      send(shot.uniforms, e)
      e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: shot.areas.count)
    }
  }

  private static func softTexture(_ on: Surface) -> MTLTexture? {
    if let t = on.under { return t }
    let f = soft / on.full
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: max(1, Int(on.pixels.width * f)), height: max(1, Int(on.pixels.height * f)), mipmapped: false)
    d.storageMode = .private
    d.usage = [.renderTarget, .shaderRead]
    on.under = device?.makeTexture(descriptor: d)
    return on.under
  }

  /// What is showing now, as an image: still pictures and tests.
  func snapshot() -> NSImage? {
    guard let device = Self.device, let queue = Self.queue, let programs = Self.programs[engine.iron], surface.pixels.width > 4, let p = page() else { return nil }
    let shot = shot()
    p.canvas.draw(shot.engine, ticks: shot.ticks)
    let size = CGSize(width: pixels.width / scale, height: pixels.height / scale)
    let w = Int(pixels.width), h = Int(pixels.height)
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
    d.storageMode = .shared
    d.usage = [.renderTarget, .shaderRead]
    guard let target = device.makeTexture(descriptor: d), let buffer = queue.makeCommandBuffer() else { return nil }
    drawing.sync { Self.encode(programs, buffer, shot, surface, p, target) }
    buffer.commit()
    buffer.waitUntilCompleted()
    gpuTime = (buffer.gpuEndTime - buffer.gpuStartTime) * 1000
    var bytes = [UInt8](repeating: 0, count: w * h * 4)
    target.getBytes(&bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
    // Pure light has no cover, and Core Graphics skips pixels without any (the screen doesn't).
    for i in stride(from: 0, to: bytes.count, by: 4) where bytes[i + 3] == 0 && (bytes[i] | bytes[i + 1] | bytes[i + 2]) != 0 { bytes[i + 3] = 1 }
    guard let data = CGDataProvider(data: Data(bytes) as CFData),
          let image = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                              provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
    return NSImage(cgImage: image, size: size)
  }

  /// One control alone, some time into its effect: the thumbnails in Settings.
  static func picture(_ o: ISAThemeOptions, size: CGSize, unit: CGFloat, scale: CGFloat, places: [ISAThemePlace?], boxes: [ISAThemeBox] = [], after seconds: Double, _ start: (ISAThemeEngine) -> Void) -> NSImage? {
    let v = ISAThemeView(o)
    v.pixels = CGSize(width: ceil(size.width * scale), height: ceil(size.height * scale))
    v.scale = scale
    v.unit = unit
    v.surface = Surface(v.pixels, scale * unit)
    v.engine.still = false
    v.engine.set(places: places, boxes: boxes)
    v.engine.step(1.0 / 60)
    start(v.engine)
    v.advance(seconds)
    return v.snapshot()
  }
}
