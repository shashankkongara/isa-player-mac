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
  private static var pipeline: MTLRenderPipelineState?
  private static var building = false
  /// The screen's own clock on macOS 14 and later, a timer before that.
  private var link: AnyObject?
  private var last: CFTimeInterval = 0
  private var uniforms: [Float] = []

  /// Memory shared by Core Graphics and the GPU; three, so a picture being shown is never written to.
  private final class Page { let canvas: ISAThemeCanvas; let texture: MTLTexture; var busy = false; init(_ c: ISAThemeCanvas, _ t: MTLTexture) { canvas = c; texture = t } }
  private var pages: [Page] = []
  private var pixels = CGSize.zero
  private var scale: CGFloat = 2

  /// For the performance check: average GPU and main-thread time of a picture (ms), pictures drawn.
  private(set) var gpuTime = 0.0, cpuTime = 0.0, drawn = 0

  private static let sharpest: CGFloat = 2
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
    Self.build { [weak self] in self?.refresh() }
  }

  required init?(coder: NSCoder) { fatalError() }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Compiled once, off the main thread; the first pictures wait for it.
  private static var waiting: [() -> Void] = []
  static func build(_ done: @escaping () -> Void) {
    if pipeline != nil { return done() }
    waiting.append(done)
    guard !building, let device else { return }
    building = true
    DispatchQueue.global(qos: .userInitiated).async {
      var made: MTLRenderPipelineState?
      do {
        let lib = try device.makeLibrary(source: ISAThemeShader.source, options: nil)
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = lib.makeFunction(name: "themeVertex")
        d.fragmentFunction = lib.makeFunction(name: "themeFragment")
        d.colorAttachments[0].pixelFormat = .bgra8Unorm
        made = try device.makeRenderPipelineState(descriptor: d)
      } catch { NSLog("ISA theme: %@", "\(error)") }
      DispatchQueue.main.async { pipeline = made; waiting.forEach { $0() }; waiting = [] }
    }
  }

  // MARK: Size

  func set(unit u: CGFloat) { if u != unit { unit = u; pages = []; needsLayout = true } }

  override func layout() {
    super.layout()
    guard bounds.width > 4, bounds.height > 4 else { return }
    // Fire and smoke are soft: beyond this many pixels per unit they cost GPU time the film needs, not looks.
    // (On a 6K monitor this is a third of the pixels. The labels are drawn apart, at full sharpness.)
    let s = min(window?.backingScaleFactor ?? 2, Self.sharpest / unit)
    let size = CGSize(width: ceil(bounds.width * s), height: ceil(bounds.height * s))
    metal.frame = bounds
    metal.contentsScale = s
    if size != pixels || s != scale || pages.isEmpty {
      pixels = size
      scale = s
      metal.drawableSize = size
      pages = []
    }
    refresh()
    updateRunning()
  }

  private func page() -> Page? {
    if let p = pages.first(where: { !$0.busy }) { return p }
    guard pages.count < 3, let device = Self.device else { return nil }
    let w = Int(pixels.width), h = Int(pixels.height)
    let align = device.minimumLinearTextureAlignment(for: .bgra8Unorm), row = (w * 4 + align - 1) / align * align
    guard w > 0, h > 0, let b = device.makeBuffer(length: row * h, options: .storageModeShared) else { return nil }
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
    d.storageMode = .shared
    d.usage = .shaderRead
    guard let t = b.makeTexture(descriptor: d, offset: 0, bytesPerRow: row),
          let c = ISAThemeCanvas(memory: b.contents(), width: w, height: h, rowBytes: row, scale: Double(scale * unit)) else { return nil }
    let p = Page(c, t)
    pages.append(p)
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
    if frozen || (link == nil && window != nil) { DispatchQueue.main.async { [weak self] in guard let self, self.stale, self.link == nil else { return }; self.engine.step(1.0 / 60); self.draw(0) } }
  }

  @objc private func tick() {
    let now = CACurrentMediaTime(), dt = last == 0 ? 1.0 / 60 : min(0.05, max(0, now - last))
    last = now
    beforeStep?()
    if engine.quiet, !stale { pace(30); engine.step(dt); return }
    pace(engine.calm ? 30 : 60)
    engine.step(dt)
    onStep?()
    draw(dt)
  }

  /// Let `seconds` pass without showing it (tests and still pictures).
  func advance(_ seconds: Double) {
    var t = 0.0
    while t < seconds {
      engine.step(1.0 / 60)
      page()?.canvas.draw(engine, dt: 1.0 / 60, ticks: ticks)
      t += 1.0 / 60
    }
    onStep?()
    refresh()
  }

  private func draw(_ dt: Double) {
    guard let pipeline = Self.pipeline, let queue = Self.queue, pixels.width > 4, let p = page() else { return }
    let began = CACurrentMediaTime()
    p.canvas.draw(engine, dt: dt, ticks: ticks)
    engine.uniforms(size: CGSize(width: bounds.width / unit, height: bounds.height / unit), pixelsPerUnit: Double(scale * unit), into: &uniforms)
    guard let target = metal.nextDrawable(), let buffer = queue.makeCommandBuffer() else { return }
    stale = false
    encode(buffer, pipeline, p, target.texture)
    p.busy = true
    buffer.addCompletedHandler { [weak self] b in
      let ms = (b.gpuEndTime - b.gpuStartTime) * 1000
      DispatchQueue.main.async {
        p.busy = false
        guard let self else { return }
        self.drawn += 1
        self.gpuTime += (ms - self.gpuTime) / min(60, Double(self.drawn))
      }
    }
    buffer.present(target)
    buffer.commit()
    cpuTime += ((CACurrentMediaTime() - began) * 1000 - cpuTime) / min(60, Double(drawn + 1))
  }

  private func encode(_ buffer: MTLCommandBuffer, _ pipeline: MTLRenderPipelineState, _ p: Page, _ target: MTLTexture) {
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = target
    pass.colorAttachments[0].loadAction = .dontCare
    pass.colorAttachments[0].storeAction = .store
    guard let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
    e.setRenderPipelineState(pipeline)
    uniforms.withUnsafeBytes { e.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0) }
    e.setFragmentTexture(p.texture, index: 0)
    e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    e.endEncoding()
  }

  /// What is showing now, as an image: still pictures and tests.
  func snapshot() -> NSImage? {
    guard let device = Self.device, let queue = Self.queue, let pipeline = Self.pipeline, pixels.width > 4, let p = page() else { return nil }
    p.canvas.draw(engine, dt: 0, ticks: ticks)
    let size = CGSize(width: pixels.width / scale, height: pixels.height / scale)
    engine.uniforms(size: CGSize(width: size.width / unit, height: size.height / unit), pixelsPerUnit: Double(scale * unit), into: &uniforms)
    let w = Int(pixels.width), h = Int(pixels.height)
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
    d.storageMode = .shared
    d.usage = [.renderTarget, .shaderRead]
    guard let target = device.makeTexture(descriptor: d), let buffer = queue.makeCommandBuffer() else { return nil }
    encode(buffer, pipeline, p, target)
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
    v.engine.still = false
    v.engine.set(places: places, boxes: boxes)
    v.engine.step(1.0 / 60)
    start(v.engine)
    v.advance(seconds)
    return v.snapshot()
  }
}
