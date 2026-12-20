//
//  ViewLayer.swift
//  ISA Player
//
//  Created by lhc on 27/1/2017.
//  Copyright © 2017 lhc. All rights reserved.
//

import Cocoa
import OpenGL.GL
import OpenGL.GL3

let glVersions: [CGLOpenGLProfile] = [
    kCGLOGLPVersion_3_2_Core,
    kCGLOGLPVersion_Legacy
]

let glFormatBase: [CGLPixelFormatAttribute] = [
    kCGLPFAOpenGLProfile,
    kCGLPFAAccelerated,
    kCGLPFADoubleBuffer
]

let glFormatSoftwareBase: [CGLPixelFormatAttribute] = [
    kCGLPFAOpenGLProfile,
    kCGLPFARendererID,
    CGLPixelFormatAttribute(UInt32(kCGLRendererGenericFloatID)),
    kCGLPFADoubleBuffer
]

let glFormatOptional: [[CGLPixelFormatAttribute]] = [
    [kCGLPFABackingStore],
    [kCGLPFAAllowOfflineRenderers]
]

let glFormat10Bit: [CGLPixelFormatAttribute] = [
    kCGLPFAColorSize,
    _CGLPixelFormatAttribute(rawValue: 64),
    kCGLPFAColorFloat
]

let glFormatAutoGPU: [CGLPixelFormatAttribute] = [
    kCGLPFASupportsAutomaticGraphicsSwitching
]

let attributeLookUp: [UInt32: String] = [
    kCGLOGLPVersion_3_2_Core.rawValue: "kCGLOGLPVersion_3_2_Core",
    kCGLOGLPVersion_Legacy.rawValue: "kCGLOGLPVersion_Legacy",
    kCGLPFAOpenGLProfile.rawValue: "kCGLPFAOpenGLProfile",
    UInt32(kCGLRendererGenericFloatID): "kCGLRendererGenericFloatID",
    kCGLPFARendererID.rawValue: "kCGLPFARendererID",
    kCGLPFAAccelerated.rawValue: "kCGLPFAAccelerated",
    kCGLPFADoubleBuffer.rawValue: "kCGLPFADoubleBuffer",
    kCGLPFABackingStore.rawValue: "kCGLPFABackingStore",
    kCGLPFAColorSize.rawValue: "kCGLPFAColorSize",
    kCGLPFAColorFloat.rawValue: "kCGLPFAColorFloat",
    kCGLPFAAllowOfflineRenderers.rawValue: "kCGLPFAAllowOfflineRenderers",
    kCGLPFASupportsAutomaticGraphicsSwitching.rawValue: "kCGLPFASupportsAutomaticGraphicsSwitching"
]

/// OpenGL layer for `VideoView`.
///
/// This class is structured to make it easier to compare it to the reference implementation in the mpv player. Methods and statements
/// are in the same order as found in the mpv source. However there are differences that cause the implementation to not match up. For
/// example ISA Player draws using a background thread whereas mpv uses the main thread. When ISA Player tested drawing on the main thread
/// the sliding animation to show and hide the side panels was _very_ slugish and moving the floating OSC was jerky.
class ViewLayer: CAOpenGLLayer {

  private weak var videoView: VideoView!

  private let mpvGLQueue = DispatchQueue(label: "com.isaplayer.app.mpvgl", qos: .userInteractive)

  private var bufferDepth: GLint = 8

  private let cglContext: CGLContextObj
  private let cglPixelFormat: CGLPixelFormatObj

  /// Lock to single thread calls to `display`.
  private let displayLock: NSLocking

  private var fbo: GLint = 1

  /// Lock used to allow the main thread priority access to `displayLock`.
  private var mainThreadPriorityLock = MainThreadPriorityLock()

  /// When `true` the frame needs to be rendered.
  @Atomic private var needsFlip = false

  /// When `true` drawing will proceed even if mpv indicates nothing needs to be done.
  @Atomic private var forceDraw = false

  /// Indicates whether the view is being rendered as part of a live resizing operation.
  ///
  /// This flag is used to manage setting of the
  /// [isAsynchronous](https://developer.apple.com/documentation/quartzcore/caopengllayer/isasynchronous)
  /// property. When `isAsynchronous` is `true` [canDraw](https://developer.apple.com/documentation/quartzcore/caopengllayer/candraw(incglcontext:pixelformat:forlayertime:displaytime:))
  /// is called periodically to determine if the OpenGL content should be updated. This is used when the window is being resized. When [windowDidEndLiveResize](https://developer.apple.com/documentation/appkit/nswindowdelegate/windowdidendliveresize(_:))
  /// is called it is important to not set `isAsynchronous` to `false` until a draw has occurred. Setting this flag to `false`
  /// will cause `canDraw` to set `isAsynchronous` to `false` only once another drawing is in process. This reduces the
  /// likelihood of seeing a very short momentary black screen when exiting full screen mode.
  @Atomic var inLiveResize: Bool = false {
    didSet {
      if inLiveResize {
        isAsynchronous = true
      }
      update(force: true)
    }
  }

  /// Returns an initialized `ViewLayer` object.
  ///
  /// For the display lock a recursive lock is needed because the call to `CATransaction.flush()` in `display` calls
  /// `display_if_needed` which will then call `display` if layout is needed. See the discussion in PR
  /// [#5029](https://github.com/iina/iina/pull/5029).
  /// - Parameter videoView: The view this layer will be associated with.
  init(_ videoView: VideoView) {
    self.videoView = videoView
    (cglPixelFormat, bufferDepth) = ViewLayer.createPixelFormat(videoView.player)
    cglContext = ViewLayer.createContext(cglPixelFormat)
    displayLock = NSRecursiveLock()
    super.init()
    autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
    backgroundColor = NSColor.black.cgColor
    if bufferDepth > 8 {
      contentsFormat = .RGBA16Float
    }
    isAsynchronous = false
    // when resized but mpv hasn't rendered a new frame,
    // the old content's aspect ratio should be preserved.
    contentsGravity = .resizeAspectFill
  }

  /// Returns an initialized shadow copy of the given layer with custom instance variables copied from `layer`.
  ///
  /// This initializer will be used when `MainWindowController.windowDidChangeBackingProperties` changes
  /// [contentsScale](https://developer.apple.com/documentation/quartzcore/calayer/1410746-contentsscale).
  /// To trigger this start ISA Player playing on an external monitor with a different scale factor with a MacBook in closed clamshell mode then
  /// unplug the external monitor.
  /// - Parameter layer: The layer from which custom fields should be copied.
  override init(layer: Any) {
    let previousLayer = layer as! ViewLayer
    videoView = previousLayer.videoView
    cglPixelFormat = previousLayer.cglPixelFormat
    cglContext = previousLayer.cglContext
    displayLock = previousLayer.displayLock
    super.init(layer: layer)
    autoresizingMask = previousLayer.autoresizingMask
    backgroundColor = previousLayer.backgroundColor
    wantsExtendedDynamicRangeContent = previousLayer.wantsExtendedDynamicRangeContent
    contentsFormat = previousLayer.contentsFormat
    inLiveResize = previousLayer.inLiveResize
    isAsynchronous = previousLayer.isAsynchronous
    Logger.log("Created view layer shadow copy")
  }

  required init?(coder aDecoder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  // MARK: - Draw

  override func canDraw(inCGLContext ctx: CGLContextObj, pixelFormat pf: CGLPixelFormatObj,
                        forLayerTime t: CFTimeInterval, displayTime ts: UnsafePointer<CVTimeStamp>?) -> Bool {
    // When in live resize, skip all drawing calls on the main thread.
    // Setting isAsynchronous = true is enough to prevent jittering.
    guard !(inLiveResize && Thread.isMainThread) else { return false }
    return videoView.$isUninited.withReadLock() { isUninited in
      guard !isUninited else { return false }
      if !inLiveResize {
        isAsynchronous = false
      }
      // Held, or a hand-over waits and this isn't its draw (e.g. one AppKit asked for on the main
      // thread): mpv's picture has changed and must only show with the hand-over's transform.
      if isaZoomLock.withLock({ isaHoldDraws || (isaHandover != nil && isaHandoverFrame == nil) }) { return false }
      return forceDraw || isaHandoverFrame != nil || videoView.player.mpv.shouldRenderUpdateFrame()
    }
  }

  override func draw(inCGLContext ctx: CGLContextObj, pixelFormat pf: CGLPixelFormatObj,
                     forLayerTime t: CFTimeInterval, displayTime ts: UnsafePointer<CVTimeStamp>?) {
    videoView.$isUninited.withReadLock() { isUninited in
      guard !isUninited else { return }

      needsFlip = false
      forceDraw = false

      let mpv = videoView.player.mpv!

      glClear(GLbitfield(GL_COLOR_BUFFER_BIT))

      var i: GLint = 0
      glGetIntegerv(GLenum(GL_DRAW_FRAMEBUFFER_BINDING), &i)
      var dims: [GLint] = [0, 0, 0, 0]
      glGetIntegerv(GLenum(GL_VIEWPORT), &dims);

      var flip: CInt = 1

      withUnsafeMutablePointer(to: &flip) { flip in
        if let context = mpv.mpvRenderContext {
          fbo = i != 0 ? i : fbo

          // ISA: on the black bar zoom's hand-over frame, tell mpv the target is one pixel wider
          // than it is (that column falls outside the buffer). A new size makes libmpv re-read the
          // crop/fill settings right here, so this very frame is drawn with them (see isaHandover).
          let isaExtra: GLint = isaHandoverFrame != nil ? 1 : 0
          var data = mpv_opengl_fbo(fbo: Int32(fbo),
                                    w: Int32(dims[2] + isaExtra),
                                    h: Int32(dims[3]),
                                    internal_format: 0)
          // ISA: while a zoom move with subtitles runs, a picture is drawn at once (not held until
          // the film's next frame is due), so the move keeps the screen's rate.
          var isaBlock: CInt = isaZoomLock.withLock({ isaMoving }) ? 0 : 1
          // ISA: mpv reads the subtitle settings while drawing; they can't change meanwhile, and
          // the transform made for them is shown with this picture (see isaTryStep).
          isaRenderLock.lock()
          isaRenderLocked = true
          withUnsafeMutablePointer(to: &data) { data in
            withUnsafeMutablePointer(to: &bufferDepth) { bufferDepth in
              withUnsafeMutablePointer(to: &isaBlock) { block in
                var params: [mpv_render_param] = [
                  mpv_render_param(type: MPV_RENDER_PARAM_OPENGL_FBO, data: .init(data)),
                  mpv_render_param(type: MPV_RENDER_PARAM_FLIP_Y, data: .init(flip)),
                  mpv_render_param(type: MPV_RENDER_PARAM_DEPTH, data:.init(bufferDepth)),
                  mpv_render_param(type: MPV_RENDER_PARAM_BLOCK_FOR_TARGET_TIME, data: .init(block)),
                  mpv_render_param()
                ]
                mpv_render_context_render(context, &params)
                ignoreGLError()
              }
            }
          }
        } else {
          glClearColor(0, 0, 0, 1)
          glClear(GLbitfield(GL_COLOR_BUFFER_BIT))
        }
      }
      glFlush()
      if let handover = isaHandoverFrame {
        // Same transaction as this frame's picture (see update), so both reach the screen together.
        transform = handover.transform
        PlayerCore.isaZoomLog("handover drawn")
        isaZoomLock.withLock { if isaHandover?.id == handover.id { isaHandover = nil } }
        isaHandoverFrame = nil
      } else if isaRenderLocked, let t = isaStepTransform {
        // A zoom step with subtitles: the transform for the subtitle settings this picture has.
        transform = t
      }
      if isaRenderLocked { isaRenderLocked = false; isaRenderLock.unlock() }
      if ViewLayer.isaProbePath != nil { isaProbe(width: Int(dims[2]), height: Int(dims[3])) }
      if ViewLayer.isaSubProbe != nil { isaSubtitleProbe(width: Int(dims[2]), height: Int(dims[3])) }

      let handler = snapshotLock.withLock { () -> ((NSImage?) -> Void)? in
        let handler = pendingSnapshotHandler
        pendingSnapshotHandler = nil
        return handler
      }
      if let handler {
        let image = framebufferSnapshot(width: Int(dims[2]), height: Int(dims[3]))
        handler(image)
      }
    }
  }

  // MARK: - ISA Player frame probe (testing)

  /// Set (`script-message isa-ui probe <file>` / `probe off`) to log, for every frame drawn, where
  /// the picture's edges are on screen. Used to check that zoom animations move evenly and never
  /// show a wrong-sized or black frame.
  static var isaProbePath: String?
  private static var isaProbeLines: [String] = []

  static func isaProbeFlush() {
    guard let path = isaProbePath else { return }
    try? isaProbeLines.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
    try? isaProbeNotes.joined(separator: "\n").write(toFile: path + ".notes", atomically: true, encoding: .utf8)
    isaProbeLines = []
    isaProbeNotes = []
  }

  static func isaProbeNote(_ text: String) {
    isaProbeLock.withLock { isaProbeNotes.append(String(format: "%.4f ", CACurrentMediaTime()) + text) }
  }
  private static let isaProbeLock = Lock()
  static var isaProbeNotes: [String] = []

  private func isaProbe(width: Int, height: Int) {
    guard width > 8, height > 8 else { return }
    glBindFramebuffer(GLenum(GL_READ_FRAMEBUFFER), GLuint(fbo))
    func edges(x: Int, y: Int, w: Int, h: Int) -> (Int, Int) {
      var pixels = [UInt8](repeating: 0, count: w * h * 4)
      glReadPixels(GLint(x), GLint(y), GLsizei(w), GLsizei(h), GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE), &pixels)
      let count = w * h
      var first = -1, last = -1
      for i in 0..<count where Int(pixels[i * 4]) + Int(pixels[i * 4 + 1]) + Int(pixels[i * 4 + 2]) > 24 {
        if first < 0 { first = i }
        last = i
      }
      return (first, last)
    }
    // Two columns and one row, so a dark patch in the scene can't hide an edge.
    let c1 = edges(x: width / 2, y: 0, w: 1, h: height)
    let c2 = edges(x: width / 3, y: 0, w: 1, h: height)
    let r = edges(x: 0, y: height / 2, w: width, h: 1)
    let lo = [c1.0, c2.0].filter { $0 >= 0 }.min() ?? -1
    let hi = max(c1.1, c2.1)
    ViewLayer.isaProbeLines.append(String(format: "%.4f %d %d %d %d %d %d", CACurrentMediaTime(), width, height,
                                          lo, hi, r.0, r.1))
  }

  // MARK: - ISA Player subtitle probe (testing)

  /// Set (`script-message isa-ui subprobe <file>` / `subprobe off`) to save, for every frame drawn,
  /// the lower part of the picture exactly as rendered (grey, half size) with the playback time and
  /// the subtitle text mpv reports. `isa-build/tools/subflicker.py` reads the file and finds frames
  /// where a subtitle blinks, is missing or is drawn wrong.
  static var isaSubProbe: FileHandle? {
    get { isaSubProbeLock.withLock { isaSubProbeHandle } }
    set { isaSubProbeLock.withLock { try? isaSubProbeHandle?.close(); isaSubProbeHandle = newValue } }
  }
  private static var isaSubProbeHandle: FileHandle?
  private static let isaSubProbeLock = Lock()

  private var isaOffscreenFBO: GLuint = 0
  private var isaOffscreenTexture: GLuint = 0
  private var isaOffscreenSize = (0, 0)

  /// Renders the next frame into an offscreen buffer (same OpenGL context, same mpv call as
  /// `draw`) and hands it to the subtitle probe. The OpenGL context is locked by the caller.
  private func isaProbeOffscreen(_ context: OpaquePointer) {
    let scale = contentsScale
    let width = max(16, Int(bounds.width * scale)), height = max(16, Int(bounds.height * scale))
    if isaOffscreenFBO == 0 || isaOffscreenSize != (width, height) {
      if isaOffscreenFBO != 0 { glDeleteFramebuffers(1, &isaOffscreenFBO); glDeleteTextures(1, &isaOffscreenTexture) }
      glGenTextures(1, &isaOffscreenTexture)
      glBindTexture(GLenum(GL_TEXTURE_2D), isaOffscreenTexture)
      glTexImage2D(GLenum(GL_TEXTURE_2D), 0, bufferDepth > 8 ? GL_RGBA16F : GL_RGBA8, GLsizei(width), GLsizei(height), 0,
                   GLenum(GL_RGBA), GLenum(bufferDepth > 8 ? GL_FLOAT : GL_UNSIGNED_BYTE), nil)
      glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MIN_FILTER), GL_LINEAR)
      glBindTexture(GLenum(GL_TEXTURE_2D), 0)
      glGenFramebuffers(1, &isaOffscreenFBO)
      glBindFramebuffer(GLenum(GL_FRAMEBUFFER), isaOffscreenFBO)
      glFramebufferTexture2D(GLenum(GL_FRAMEBUFFER), GLenum(GL_COLOR_ATTACHMENT0), GLenum(GL_TEXTURE_2D), isaOffscreenTexture, 0)
      isaOffscreenSize = (width, height)
    }
    glBindFramebuffer(GLenum(GL_FRAMEBUFFER), isaOffscreenFBO)
    glViewport(0, 0, GLsizei(width), GLsizei(height))
    var flip: CInt = 1
    var data = mpv_opengl_fbo(fbo: Int32(isaOffscreenFBO), w: Int32(width), h: Int32(height), internal_format: 0)
    withUnsafeMutablePointer(to: &flip) { flip in
      withUnsafeMutablePointer(to: &data) { data in
        withUnsafeMutablePointer(to: &bufferDepth) { bufferDepth in
          var params: [mpv_render_param] = [
            mpv_render_param(type: MPV_RENDER_PARAM_OPENGL_FBO, data: .init(data)),
            mpv_render_param(type: MPV_RENDER_PARAM_FLIP_Y, data: .init(flip)),
            mpv_render_param(type: MPV_RENDER_PARAM_DEPTH, data: .init(bufferDepth)),
            mpv_render_param()
          ]
          mpv_render_context_render(context, &params)
          ignoreGLError()
        }
      }
    }
    glFlush()
    let shown = fbo
    fbo = GLint(isaOffscreenFBO)
    isaSubtitleProbe(width: width, height: height)
    fbo = shown
    glBindFramebuffer(GLenum(GL_FRAMEBUFFER), 0)
  }

  private func isaSubtitleProbe(width: Int, height: Int) {
    guard width > 8, height > 8, ViewLayer.isaSubProbe != nil else { return }
    glBindFramebuffer(GLenum(GL_READ_FRAMEBUFFER), GLuint(fbo))
    // The layer is drawn flipped; the picture's bottom is at the top of the framebuffer rows read here.
    let bandHeight = height * 2 / 5
    var pixels = [UInt8](repeating: 0, count: width * bandHeight * 4)
    glPixelStorei(GLenum(GL_PACK_ALIGNMENT), 1)
    glReadPixels(0, 0, GLsizei(width), GLsizei(bandHeight), GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE), &pixels)
    let w = width / 2, h = bandHeight / 2
    var grey = [UInt8](repeating: 0, count: w * h)
    for y in 0..<h {
      for x in 0..<w {
        let i = (y * 2 * width + x * 2) * 4
        grey[y * w + x] = UInt8((Int(pixels[i]) + Int(pixels[i + 1]) * 2 + Int(pixels[i + 2])) / 4)
      }
    }
    let mpv = videoView.player.mpv!
    let text = (mpv.getString(MPVProperty.subText) ?? "").replacingOccurrences(of: "\n", with: " / ")
    let header = String(format: "ISAF %.4f %.4f %d %d %d\n", CACurrentMediaTime(), mpv.getDouble(MPVProperty.timePos), w, h,
                        text.utf8.count)
    var data = Data(header.utf8)
    data.append(Data(text.utf8))
    data.append(Data(grey))
    // Written under the lock, so the file can't be closed halfway by "subprobe off".
    ViewLayer.isaSubProbeLock.withLock { try? ViewLayer.isaSubProbeHandle?.write(contentsOf: data) }
  }

  // MARK: - Snapshot

  private let snapshotLock = Lock()
  private var pendingSnapshotHandler: ((NSImage?) -> Void)?

  /// Capture the next rendered frame as an `NSImage`. Forces a redraw so this works while paused.
  func captureSnapshot() async -> NSImage? {
    await withCheckedContinuation { continuation in
      // Drop any previous in-flight request — only the latest caller wins.
      let previous = snapshotLock.withLock { () -> ((NSImage?) -> Void)? in
        let previous = pendingSnapshotHandler
        pendingSnapshotHandler = { image in
          continuation.resume(returning: image)
        }
        return previous
      }
      previous?(nil)
      update(force: true)
    }
  }

  override func copyCGLPixelFormat(forDisplayMask mask: UInt32) -> CGLPixelFormatObj { cglPixelFormat }

  override func copyCGLContext(forPixelFormat pf: CGLPixelFormatObj) -> CGLContextObj { cglContext }

  /// Reload the content of this layer.
  /// - Important: Because this method is called by tasks on the `mpvGLQueue` an explicit
  ///     [CATransaction](https://developer.apple.com/documentation/quartzcore/catransaction) **must**
  ///     be used. Otherwise if `CA_ASSERT_MAIN_THREAD_TRANSACTIONS` is set to check for unintended UI operations on
  ///     something other than the main thread, ISA Player will crash with a SIGABRT reporting "an implicit transaction wasn't created on a
  ///     main thread". See issue [#5038](https://github.com/iina/iina/issues/5038).
  override func display() {

    // May need to block other threads to allow the main thread to lock displayLock.
    mainThreadPriorityLock.beforeLocking()
    displayLock.lock()
    defer { displayLock.unlock() }
    mainThreadPriorityLock.afterLocked()

    let isUpdate = needsFlip

    if Thread.isMainThread {
      super.display()
    } else {
      // When not on the main thread use an explicit transaction.
      CATransaction.begin()
      super.display()
      CATransaction.commit()
    }

    // The call to commit will not render the explicit transaction if it is nested in an implicit
    // transaction. This can happen when drawing is being forced after a change to the view such as
    // resizing. Must call flush to ensure any implicit transaction is flushed.
    CATransaction.flush()

    guard isUpdate && needsFlip else { return }

    // Must lock the OpenGL context before calling mpv render methods. The OpenGL context must
    // always be locked before locking the isUninited lock to avoid deadlocks.
    videoView.player.mpv.lockAndSetOpenGLContext()
    defer { videoView.player.mpv.unlockOpenGLContext() }
    videoView.$isUninited.withReadLock() { isUninited in
      guard !isUninited else { return }

      // Neither canDraw nor draw(inCGLContext:) were called by AppKit, needs a skip render.
      // This can happen when ISA Player is playing in another space, as might occur when just playing
      // audio. See issue #5025.
      if ViewLayer.isaSubProbe != nil, let renderContext = videoView.player.mpv.mpvRenderContext,
         videoView.player.mpv.shouldRenderUpdateFrame() {
        // Testing: the window is covered, so macOS did not ask for a picture. Draw this frame into
        // an offscreen buffer the same way, so subtitle tests work without bringing the window up.
        isaProbeOffscreen(renderContext)
        return
      }
      if let renderContext = videoView.player.mpv.mpvRenderContext,
         videoView.player.mpv.shouldRenderUpdateFrame() {
        var skip: CInt = 1
        var blockForTargetTime: CInt = 0
        withUnsafeMutablePointer(to: &skip) { skip in
          withUnsafeMutablePointer(to: &blockForTargetTime) { blockForTargetTime in
            var params: [mpv_render_param] = [
              mpv_render_param(type: MPV_RENDER_PARAM_SKIP_RENDERING, data: .init(skip)),
              // avoid additional waiting time during full-screen animation 
              mpv_render_param(type: MPV_RENDER_PARAM_BLOCK_FOR_TARGET_TIME, data: .init(blockForTargetTime)),
              mpv_render_param()
            ]
            mpv_render_context_render(renderContext, &params)
          }
        }
      }
    }
  }

  /// Change the window's size, layers and animations in one step that reaches the screen whole. The film's
  /// own thread waits until then: its picture for the new size would show in the old window, or the other
  /// way round, for a few frames (a far too big or too small picture, 50 ms in 4K).
  /// `change` gets a closure that draws the current picture at the new size.
  func isaInOneStep(_ change: (_ draw: () -> Void) -> Void) {
    mainThreadPriorityLock.beforeLocking()
    displayLock.lock()
    mainThreadPriorityLock.afterLocked()
    defer { displayLock.unlock() }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    change { forceDraw = true; super.display() }
    CATransaction.commit()
    CATransaction.flush()
  }

  func update(force: Bool = false) {
    mpvGLQueue.async { [self] in
      // ISA black bar zoom hand-over: draw this frame inside one transaction with the new
      // transform, so the new picture and the new transform show up on the same screen refresh.
      isaHandoverFrame = isaZoomLock.withLock { isaHoldDraws ? nil : isaHandover }
      // A zoom step's transform is also set while drawing: no implicit (animated) change, or the
      // shown transform would trail the subtitle settings drawn for it.
      let inTransaction = isaHandoverFrame != nil || isaZoomLock.withLock({ isaMoving })
      if inTransaction { CATransaction.begin(); CATransaction.setDisableActions(true) }
      if force { forceDraw = true }
      needsFlip = true
      display()
      // Not drawn (held or not ready): the hand-over stays queued for the next frame.
      isaHandoverFrame = nil
      if inTransaction { CATransaction.commit() }

    }
  }

  // MARK: - ISA Player: black bar zoom hand-over

  /// The black bar zoom (ISABlackBars.swift) moves the picture with this layer's transform, which
  /// the screen updates on every refresh, and switches mpv's crop/fill only at its start or end.
  /// That switch and the matching transform must land on the same frame, or one frame shows the
  /// picture double-zoomed or snapped back: the switch is made while drawing is held, then the next
  /// frame is drawn one pixel wider (libmpv picks up new settings at once when the size changes)
  /// and gets the transform in the same transaction.
  struct ISAHandover { let id: Int; let transform: CATransform3D }
  private let isaZoomLock = NSLock()
  private var isaHoldDraws = false
  private var isaHandover: ISAHandover?
  private var isaHandoverIDs = 0
  /// Only touched on mpvGLQueue.
  private var isaHandoverFrame: ISAHandover?

  /// Zoom moves with subtitles on screen. The layer transform moves the picture mpv draws, and
  /// mpv draws the subtitles corrected for that transform (ISAFillScreen), so every picture must be
  /// shown with the transform its subtitles were set for, also mpv's own next film frame drawn
  /// between two steps. The subtitle settings change only under `isaRenderLock`, which a draw
  /// holds while mpv renders, and every draw then shows `isaStepTransform`, the transform for the
  /// settings it was drawn with.
  private let isaRenderLock = NSLock()
  private var isaStepTransform: CATransform3D?
  /// Only touched on mpvGLQueue.
  private var isaRenderLocked = false
  private var isaMoving = false

  /// Set the subtitles for a step (`setSubtitles`, run under the lock) and the transform that goes
  /// with them, then draw. False (nothing changed) while a picture is being drawn: try next time.
  func isaTryStep(_ transform: CATransform3D, setSubtitles: () -> Void) -> Bool {
    guard isaRenderLock.try() else { return false }
    setSubtitles()
    isaStepTransform = transform
    isaRenderLock.unlock()
    isaZoomLock.withLock { isaMoving = true }
    update(force: true)
    return true
  }

  /// The move with subtitles is over: draws no longer set the transform; it is set to `final` now.
  func isaEndSteps(_ final: CATransform3D?) {
    isaRenderLock.lock()
    isaStepTransform = nil
    isaRenderLock.unlock()
    isaZoomLock.withLock { isaMoving = false }
    if let final {
      CATransaction.begin(); CATransaction.setDisableActions(true)
      transform = final
      CATransaction.commit()
    }
  }


  func isaHoldDrawing(_ hold: Bool) { isaZoomLock.withLock { isaHoldDraws = hold } }

  func isaQueueHandover(_ transform: CATransform3D) {
    // The hand-over frame sets the transform itself (mpv's picture changes with it).
    isaRenderLock.lock(); isaStepTransform = nil; isaRenderLock.unlock()
    // Also lets drawing go again (isaHoldDrawing(true) before mpv's change), in the same lock: a draw
    // between the two would show mpv's new picture with the old transform for a few frames.
    isaZoomLock.withLock {
      isaHandoverIDs += 1
      isaHandover = ISAHandover(id: isaHandoverIDs, transform: transform)
      isaHoldDraws = false
    }
    update(force: true)
  }

  var isaHandoverPending: Bool { isaZoomLock.withLock { isaHandover != nil } }

  /// Give up on a queued hand-over that wasn't drawn in time and show its transform now.
  func isaForceHandover() {
    let pending = isaZoomLock.withLock { () -> ISAHandover? in let h = isaHandover; isaHandover = nil; return h }
    guard let pending else { return }
    CATransaction.begin(); CATransaction.setDisableActions(true)
    transform = pending.transform
    CATransaction.commit()
  }

  /// Drop any queued hand-over and show the picture untransformed (file change, player closing).
  func isaResetZoomTransform() {
    isaRenderLock.lock(); isaStepTransform = nil; isaRenderLock.unlock()
    isaZoomLock.withLock { isaHandover = nil; isaHoldDraws = false; isaMoving = false }
    CATransaction.begin(); CATransaction.setDisableActions(true)
    transform = CATransform3DIdentity
    CATransaction.commit()
  }

  private func framebufferSnapshot(width: Int, height: Int) -> NSImage? {
    let bytesPerRow = width * 4
    var pixels = Data(count: height * bytesPerRow)

    // Save and restore the read framebuffer binding so we don't disturb AppKit/mpv state.
    var prevReadFBO: GLint = 0
    glGetIntegerv(GLenum(GL_READ_FRAMEBUFFER_BINDING), &prevReadFBO)
    defer { glBindFramebuffer(GLenum(GL_READ_FRAMEBUFFER), GLuint(prevReadFBO)) }

    // The layer renders into an FBO (captured as `fbo`), not the default framebuffer,
    // so we must bind that FBO as the read target and use GL_COLOR_ATTACHMENT0 — not GL_BACK.
    glBindFramebuffer(GLenum(GL_READ_FRAMEBUFFER), GLuint(fbo))
    glReadBuffer(GLenum(GL_COLOR_ATTACHMENT0))
    glPixelStorei(GLenum(GL_PACK_ALIGNMENT), 1)

    pixels.withUnsafeMutableBytes { buf in
      guard let base = buf.baseAddress else { return }
      glReadPixels(0, 0, GLsizei(width), GLsizei(height),
                   GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE), base)

      // OpenGL origin is bottom-left; CGImage expects top-left. Flip rows in place.
      var temp = [UInt8](repeating: 0, count: bytesPerRow)
      temp.withUnsafeMutableBufferPointer { tempBuf in
        let tmp = UnsafeMutableRawPointer(tempBuf.baseAddress!)
        for i in 0..<(height / 2) {
          let top = base.advanced(by: i * bytesPerRow)
          let bot = base.advanced(by: (height - 1 - i) * bytesPerRow)
          memcpy(tmp, top, bytesPerRow)
          memcpy(top, bot, bytesPerRow)
          memcpy(bot, tmp, bytesPerRow)
        }
      }
    }

    guard let provider = CGDataProvider(data: pixels as CFData) else { return nil }
    guard let cgImage = CGImage(
      width: width,
      height: height,
      bitsPerComponent: 8,
      bitsPerPixel: 32,
      bytesPerRow: bytesPerRow,
      space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
      provider: provider,
      decode: nil,
      shouldInterpolate: false,
      intent: .defaultIntent
    ) else { return nil }

    return NSImage(cgImage: cgImage, size: NSSize(width: width, height: height))
  }

  // MARK: - Core OpenGL Context and Pixel Format

  private static func createPixelFormat(_ player: PlayerCore) -> (CGLPixelFormatObj, GLint) {
    var pix: CGLPixelFormatObj?
    var depth: GLint = 8
    var err: CGLError = CGLError(rawValue: 0)
    let swRender: CocoaCbSwRenderer = player.mpv.getEnum(MPVOption.GPURendererOptions.cocoaCbSwRenderer)

    if swRender != .yes {
      (pix, depth, err) = ViewLayer.findPixelFormat(player)
    }

    if (err != kCGLNoError || pix == nil) && swRender != .no {
      (pix, depth, err) = ViewLayer.findPixelFormat(player, software: true)
    }

    guard let pixelFormat = pix, err == kCGLNoError else {
      Logger.fatal("Cannot create OpenGL pixel format!")
    }

    return (pixelFormat, depth)
  }

  private static func findPixelFormat(_ player: PlayerCore, software: Bool = false) -> (CGLPixelFormatObj?, GLint, CGLError) {
    let subsystem = Logger.makeSubsystem("layer\(player.playerNumber)", ["square.2.layers.3d.bottom.filled"])
    var pix: CGLPixelFormatObj?
    var err: CGLError = CGLError(rawValue: 0)
    var npix: GLint = 0

    for ver in glVersions {
      var glBase = software ? glFormatSoftwareBase : glFormatBase
      glBase.insert(CGLPixelFormatAttribute(ver.rawValue), at: 1)

      var glFormat = [glBase]
      if player.mpv.getFlag(MPVOption.GPURendererOptions.cocoaCb10bitContext) {
        glFormat += [glFormat10Bit]
      }
      glFormat += glFormatOptional

      if !Preference.bool(for: .forceDedicatedGPU) {
        glFormat += [glFormatAutoGPU]
      }

      for index in stride(from: glFormat.count-1, through: 0, by: -1) {
        let format = glFormat.flatMap { $0 } + [_CGLPixelFormatAttribute(rawValue: 0)]
        err = CGLChoosePixelFormat(format, &pix, &npix)

        if err == kCGLBadAttribute || err == kCGLBadPixelFormat || pix == nil {
          glFormat.remove(at: index)
        } else {
          let attArray = format.map({ (value: _CGLPixelFormatAttribute) -> String in
            return attributeLookUp[value.rawValue] ?? String(value.rawValue)
          })

          Logger.log("Created CGL pixel format with attributes: " +
                     "\(attArray.joined(separator: ", "))", subsystem: subsystem)
          return (pix, glFormat.contains(glFormat10Bit) ? 16 : 8, err)
        }
      }
    }

    let errS = String(cString: CGLErrorString(err))
    Logger.log("Couldn't create a " + "\(software ? "software" : "hardware accelerated") " +
               "CGL pixel format: \(errS) (\(err.rawValue))", subsystem: subsystem)
    let swRenderer: CocoaCbSwRenderer = player.mpv.getEnum(MPVOption.GPURendererOptions.cocoaCbSwRenderer)
    if software == false && swRenderer == .auto {
      Logger.log("Falling back to software renderer", subsystem: subsystem)
    }

    return (pix, 8, err)
  }

  private static func createContext(_ pixelFormat: CGLPixelFormatObj) -> CGLContextObj {
    var ctx: CGLContextObj?
    CGLCreateContext(pixelFormat, nil, &ctx)

    guard let ctx else {
      Logger.fatal("Cannot create OpenGL context!")
    }

    // Sync to vertical retrace.
    var i: GLint = 1
    CGLSetParameter(ctx, kCGLCPSwapInterval, &i)

    // Enable multi-threaded GL engine.
    CGLEnable(ctx, kCGLCEMPEngine)

    CGLSetCurrentContext(ctx)
    return ctx
  }

  // MARK: - ICC Profile

#if USE_ICC_PROFILE_AUTO // See VideoView.setICCProfile.
  /// Set an ICC profile for use with the mpv [icc-profile-auto](https://mpv.io/manual/stable/#options-icc-profile-auto)
  /// option.
  ///
  /// This method fulfills the mpv requirement that applications using libmpv with the render API provide the ICC profile via
  /// `MPV_RENDER_PARAM_ICC_PROFILE` in order for the `--icc-profile-auto` option to work. The ICC profile data will not
  /// be used by mpv unless the option is enabled.
  ///
  /// The ISA Player `Load ICC profile` setting is tied to the `--icc-profile-auto` option. This allows users to override ISA Player using
  /// the [--icc-profile](https://mpv.io/manual/stable/#options-icc-profile) option.
  func setRenderICCProfile(_ profile: NSColorSpace) {
    // The OpenGL context must always be locked before locking the isUninited lock to avoid
    // deadlocks.
    videoView.player.mpv.lockAndSetOpenGLContext()
    defer { videoView.player.mpv.unlockOpenGLContext() }
    videoView.$isUninited.withReadLock() { isUninited in
      guard !isUninited else { return }

      guard let renderContext = videoView.player.mpv.mpvRenderContext else { return }
      guard var iccData = profile.iccProfileData else {
        let name = profile.localizedName ?? "unnamed"
        Logger.log("Color space \(name) does not contain ICC profile data", level: .warning)
        return
      }
      iccData.withUnsafeMutableBytes { (ptr: UnsafeMutableRawBufferPointer) in
        guard let baseAddress = ptr.baseAddress, ptr.count > 0 else { return }

        let u8Ptr = baseAddress.assumingMemoryBound(to: UInt8.self)
        var icc = mpv_byte_array(data: u8Ptr, size: ptr.count)
        withUnsafeMutableBytes(of: &icc) { (ptr: UnsafeMutableRawBufferPointer) in
          let params = mpv_render_param(type: MPV_RENDER_PARAM_ICC_PROFILE, data: ptr.baseAddress)
          mpv_render_context_set_parameter(renderContext, params)
        }
      }
    }
  }
#endif // USE_ICC_PROFILE_AUTO

  // MARK: - Utils

  /** Check OpenGL error (for debug only). */
  func gle() {
    let e = glGetError()
    print(arc4random())
    switch e {
    case GLenum(GL_NO_ERROR):
      break
    case GLenum(GL_OUT_OF_MEMORY):
      print("GL_OUT_OF_MEMORY")
      break
    case GLenum(GL_INVALID_ENUM):
      print("GL_INVALID_ENUM")
      break
    case GLenum(GL_INVALID_VALUE):
      print("GL_INVALID_VALUE")
      break
    case GLenum(GL_INVALID_OPERATION):
      print("GL_INVALID_OPERATION")
      break
    case GLenum(GL_INVALID_FRAMEBUFFER_OPERATION):
      print("GL_INVALID_FRAMEBUFFER_OPERATION")
      break
    case GLenum(GL_STACK_UNDERFLOW):
      print("GL_STACK_UNDERFLOW")
      break
    case GLenum(GL_STACK_OVERFLOW):
      print("GL_STACK_OVERFLOW")
      break
    default:
      break
    }
  }

  func ignoreGLError() {
    glGetError()
  }
}

// MARK: - Main Thread Priority

/// Lock used to give the main thread priority access to another lock.
///
/// Testing revealed that the main thread encounters lock starvation while trying to acquire `displayLock` when the `mpvGLQueue`
/// thread is constantly locking and unlocking the lock during playback. This sometimes results in a severe hang causing the spinning
/// beach ball of death to be displayed. This lock uses a
/// [NSCondition](https://developer.apple.com/documentation/foundation/nscondition) to block other threads
/// when the main thread needs to lock a lock, giving the main thread a chance to acquire the lock.
private class MainThreadPriorityLock {

  private let lock = NSCondition()

  /// `True` when the main thread is waiting to lock a lock; `false` otherwise.
  private var needsLock = false

  /// All threads call this before attempting to lock a lock the main thread has trouble acquiring.
  ///
  /// When called by the main thread this function will record that the main thread is waiting for a lock. When called by other threads
  /// this function will block the thread if the main thread is waiting, allowing it to proceed once the main thread has locked the lock.
  func beforeLocking() {
    lock.lock()
    defer { lock.unlock() }
    guard Thread.isMainThread else {
      while needsLock { lock.wait() }
      return
    }
    needsLock = true
  }

  /// All threads call this after locking a lock the main thread has trouble acquiring.
  ///
  /// When called by the main thread this function will record that the main thread has the lock and will allow any blocked threads to
  /// proceed. When called by other threads this function does nothing. This avoids the caller only calling this when running on the
  /// main thread.
  func afterLocked() {
    guard Thread.isMainThread else { return }
    lock.lock()
    defer { lock.unlock() }
    needsLock = false
    lock.broadcast()
  }
}
