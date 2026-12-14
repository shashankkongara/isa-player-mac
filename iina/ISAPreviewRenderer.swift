//
//  ISAPreviewRenderer.swift
//  ISA Player
//
//  Makes the pictures for the seek bar preview. A second, small mpv instance opens the same file
//  with sound and subtitles off, jumps to a key frame and draws it into an offscreen OpenGL
//  texture. Because it is the same engine as playback (gpu-next + libplacebo), Dolby Vision
//  (profile 5 included), HDR tone mapping, rotation and every codec look right.
//
//  Everything here runs on one serial queue (`queue`). Nothing touches the playing mpv instance.
//

import Cocoa
import OpenGL.GL
import OpenGL.GL3

func isaPreviewLog(_ message: @autoclosure () -> String) {
  guard ISAPreviewRenderer.logging else { return }
  let line = String(format: "%.3f ", CACurrentMediaTime()) + message() + "\n"
  let url = URL(fileURLWithPath: "/tmp/isa-preview.log")
  if let h = try? FileHandle(forWritingTo: url) {
    h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close()
  } else {
    try? line.write(to: url, atomically: true, encoding: .utf8)
  }
}

final class ISAPreviewRenderer {
  /// `defaults write <bundle id> isaPreviewLog -bool YES` writes timings to /tmp/isa-preview.log.
  static let logging = UserDefaults.standard.bool(forKey: "isaPreviewLog")

  struct Frame {
    let image: CGImage
    /// Time of the key frame actually drawn.
    let time: Double
  }

  let queue = DispatchQueue(label: "com.isaplayer.preview", qos: .utility)
  let path: String
  /// Picture width in pixels; the height follows the video's shape.
  let width: Int

  private var mpv: OpaquePointer?
  private var renderContext: OpaquePointer?
  private var gl: CGLContextObj?
  private var fbo: GLuint = 0
  private var texture: GLuint = 0
  private var fboSize = (w: 0, h: 0)
  private var loaded = false
  private var failed = false
  private var startFailures = 0
  private let frameSignal = DispatchSemaphore(value: 0)
  private(set) var videoSize = (w: 0, h: 0)

  /// Exact seeking (the assistant's frame grab) instead of the nearest key frame (previews).
  let exact: Bool

  init(path: String, width: Int, exact: Bool = false) {
    self.path = path
    self.width = width
    self.exact = exact
  }

  /// Draw the key frame at or before `time`. Call on `queue`. Returns nil when the file can't be
  /// opened or the read takes too long (a stalled network drive).
  func grab(at time: Double, timeout: Double = 12) -> Frame? {
    dispatchPrecondition(condition: .onQueue(queue))
    guard !failed else { return nil }
    let t0 = CACurrentMediaTime()
    if mpv == nil {
      guard start(at: time, timeout: timeout) else { startFailures += 1; failed = startFailures >= 3; shutdown(); return nil }
      startFailures = 0
    } else {
      drainSignal()
      // Throw away events left from earlier seeks: a stale "playback restarted" would make this grab
      // render the previous picture.
      while let e = mpv_wait_event(mpv, 0), e.pointee.event_id != MPV_EVENT_NONE {}
      command(["seek", String(format: "%.3f", time), exact ? "absolute+exact" : "absolute+keyframes"])
      guard waitFor(MPV_EVENT_PLAYBACK_RESTART, timeout: timeout) else {
        isaPreviewLog("seek \(time) timed out")
        return nil
      }
    }
    guard let image = render() else { return nil }
    var pos = 0.0
    mpv_get_property(mpv, "time-pos", MPV_FORMAT_DOUBLE, &pos)
    isaPreviewLog(String(format: "grab %.1f -> key %.1f in %.0f ms", time, pos, (CACurrentMediaTime() - t0) * 1000))
    return Frame(image: image, time: pos)
  }

  /// Free the engine. Call on `queue`.
  func shutdown() {
    dispatchPrecondition(condition: .onQueue(queue))
    if let gl {
      CGLLockContext(gl); CGLSetCurrentContext(gl)
      if let renderContext {
        mpv_render_context_set_update_callback(renderContext, nil, nil)
        mpv_render_context_free(renderContext)
      }
      if fbo != 0 { glDeleteFramebuffers(1, &fbo) }
      if texture != 0 { glDeleteTextures(1, &texture) }
      CGLSetCurrentContext(nil); CGLUnlockContext(gl)
      CGLReleaseContext(gl)
    }
    renderContext = nil; gl = nil; fbo = 0; texture = 0
    if let mpv { mpv_terminate_destroy(mpv) }
    mpv = nil
    loaded = false
  }

  // MARK: - Engine

  private func start(at time: Double, timeout: Double) -> Bool {
    guard let handle = mpv_create() else { return false }
    mpv = handle
    let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
      .appendingPathComponent(Bundle.main.bundleIdentifier ?? "com.isaplayer.app", isDirectory: true)
    let options: [(String, String)] = [
      ("config", "no"), ("load-scripts", "no"), ("osc", "no"), ("osd-level", "0"),
      ("input-default-bindings", "no"), ("input-vo-keyboard", "no"), ("terminal", "no"),
      ("idle", "yes"), ("keep-open", "always"), ("pause", "yes"),
      ("resume-playback", "no"), ("save-position-on-quit", "no"),
      // Picture only: no sound, no subtitles, nothing loaded from the folder.
      ("aid", "no"), ("sid", "no"), ("audio", "no"), ("ao", "null"),
      ("sub-auto", "no"), ("audio-file-auto", "no"), ("cover-art-auto", "no"), ("autoload-files", "no"),
      ("audio-display", "no"),
      // Key frames only, and read as little of the file as possible (matters on a network drive:
      // every megabyte read here is a megabyte playback can't have at that moment).
      ("hr-seek", exact ? "yes" : "no"), ("cache", "no"), ("demuxer-readahead-secs", "0"),
      ("demuxer-max-bytes", "8MiB"), ("demuxer-max-back-bytes", "0"),
      ("demuxer-mkv-subtitle-preroll", "no"), ("demuxer-lavf-probesize", "4194304"),
      ("vd-queue-enable", "no"), ("video-latency-hacks", "yes"),
      ("vo", "libmpv"), ("hwdec", UserDefaults.standard.string(forKey: "isaPreviewHwdec") ?? "videotoolbox"),
      ("gpu-shader-cache-dir", caches.appendingPathComponent("shader-cache", isDirectory: true).path),
      ("scale", "bilinear"), ("dscale", exact ? "mitchell" : "bilinear"), ("cscale", exact ? "spline36" : "bilinear"),
      ("deband", "no"), ("dither", "no"), ("interpolation", "no"),
      ("start", String(format: "%.3f", time)),
    ]
    for (name, value) in options {
      let code = mpv_set_option_string(handle, name, value)
      if code < 0 { isaPreviewLog("option \(name)=\(value): \(String(cString: mpv_error_string(code)))") }
    }
    if ISAPreviewRenderer.logging {
      mpv_set_option_string(handle, "log-file", "/tmp/isa-preview-mpv.log")
      mpv_set_option_string(handle, "msg-level", "all=v")
    }
    guard mpv_initialize(handle) >= 0 else { return false }
    guard setupGL() else { return false }
    command(["loadfile", path])
    guard waitFor(MPV_EVENT_PLAYBACK_RESTART, timeout: max(timeout, 20)) else {
      isaPreviewLog("open timed out: \(path)")
      return false
    }
    var w: Int64 = 0, h: Int64 = 0
    mpv_get_property(handle, "video-params/dw", MPV_FORMAT_INT64, &w)
    mpv_get_property(handle, "video-params/dh", MPV_FORMAT_INT64, &h)
    var rotate: Int64 = 0
    mpv_get_property(handle, "video-params/rotate", MPV_FORMAT_INT64, &rotate)
    if rotate == 90 || rotate == 270 { swap(&w, &h) }
    guard w > 0, h > 0 else { isaPreviewLog("no video in \(path)"); return false }
    videoSize = (Int(w), Int(h))
    loaded = true
    return true
  }

  private func setupGL() -> Bool {
    var pix: CGLPixelFormatObj?
    var npix: GLint = 0
    for profile in [kCGLOGLPVersion_GL4_Core, kCGLOGLPVersion_3_2_Core] {
      let attrs: [CGLPixelFormatAttribute] = [
        kCGLPFAOpenGLProfile, CGLPixelFormatAttribute(profile.rawValue),
        kCGLPFAAccelerated, kCGLPFAAllowOfflineRenderers,
        CGLPixelFormatAttribute(0),
      ]
      if CGLChoosePixelFormat(attrs, &pix, &npix) == kCGLNoError, pix != nil { break }
    }
    guard let pix else { isaPreviewLog("no OpenGL pixel format"); return false }
    var ctx: CGLContextObj?
    CGLCreateContext(pix, nil, &ctx)
    CGLReleasePixelFormat(pix)
    guard let ctx else { isaPreviewLog("no OpenGL context"); return false }
    gl = ctx
    CGLLockContext(ctx); CGLSetCurrentContext(ctx)
    defer { CGLSetCurrentContext(nil); CGLUnlockContext(ctx) }

    let apiType = UnsafeMutableRawPointer(mutating: (MPV_RENDER_API_TYPE_OPENGL as NSString).utf8String)
    var initParams = mpv_opengl_init_params(get_proc_address: isaPreviewGLFunc, get_proc_address_ctx: nil)
    var code: CInt = -1
    withUnsafeMutablePointer(to: &initParams) { initParams in
      var params = [
        mpv_render_param(type: MPV_RENDER_PARAM_API_TYPE, data: apiType),
        mpv_render_param(type: MPV_RENDER_PARAM_OPENGL_INIT_PARAMS, data: initParams),
        mpv_render_param(),
      ]
      code = mpv_render_context_create(&renderContext, mpv, &params)
    }
    guard code >= 0, let renderContext else {
      isaPreviewLog("render context: \(String(cString: mpv_error_string(code)))")
      return false
    }
    mpv_render_context_set_update_callback(renderContext, { ctx in
      Unmanaged<DispatchSemaphore>.fromOpaque(ctx!).takeUnretainedValue().signal()
    }, Unmanaged.passUnretained(frameSignal).toOpaque())
    return true
  }

  private func ensureFBO(w: Int, h: Int) {
    guard fboSize.w != w || fboSize.h != h else { return }
    if fbo != 0 { glDeleteFramebuffers(1, &fbo) }
    if texture != 0 { glDeleteTextures(1, &texture) }
    glGenTextures(1, &texture)
    glBindTexture(GLenum(GL_TEXTURE_2D), texture)
    glTexImage2D(GLenum(GL_TEXTURE_2D), 0, GL_RGBA8, GLsizei(w), GLsizei(h), 0,
                 GLenum(GL_BGRA), GLenum(GL_UNSIGNED_INT_8_8_8_8_REV), nil)
    glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MIN_FILTER), GL_LINEAR)
    glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MAG_FILTER), GL_LINEAR)
    glBindTexture(GLenum(GL_TEXTURE_2D), 0)
    glGenFramebuffers(1, &fbo)
    glBindFramebuffer(GLenum(GL_FRAMEBUFFER), fbo)
    glFramebufferTexture2D(GLenum(GL_FRAMEBUFFER), GLenum(GL_COLOR_ATTACHMENT0), GLenum(GL_TEXTURE_2D), texture, 0)
    glBindFramebuffer(GLenum(GL_FRAMEBUFFER), 0)
    fboSize = (w, h)
  }

  /// Draw the frame mpv is showing (the first one after the seek) and read it back.
  private func render() -> CGImage? {
    guard let gl, let renderContext else { return nil }
    // The seek has restarted playback; wait for the video output to hand over the new frame.
    // The output can first repeat the old picture (a redraw) and hand over the new one a moment
    // later, so take the last frame of a burst: wait until no new frame has come for a short while.
    var haveFrame = false
    var frames = 0
    var lastFrame = 0.0
    let quiet = 0.12
    let deadline = CACurrentMediaTime() + (exact ? 6 : 2)
    while CACurrentMediaTime() < deadline {
      let now = CACurrentMediaTime()
      if mpv_render_context_update(renderContext) & UInt64(MPV_RENDER_UPDATE_FRAME.rawValue) != 0 {
        haveFrame = true
        frames += 1
        lastFrame = now
        if !exact { break }  // Seek-bar thumbnails: a key frame, the first one is it.
      } else if haveFrame, now - lastFrame >= quiet {
        break
      }
      _ = frameSignal.wait(timeout: .now() + 0.02)
    }
    if frames > 1 { isaPreviewLog("\(frames) frame updates after seek") }
    if !haveFrame { isaPreviewLog("no new frame after seek"); if exact { return nil } }

    if videoSize.w == 0 {
      var w: Int64 = 0, h: Int64 = 0
      mpv_get_property(mpv, "video-params/dw", MPV_FORMAT_INT64, &w)
      mpv_get_property(mpv, "video-params/dh", MPV_FORMAT_INT64, &h)
      var rotate: Int64 = 0
      mpv_get_property(mpv, "video-params/rotate", MPV_FORMAT_INT64, &rotate)
      if rotate == 90 || rotate == 270 { swap(&w, &h) }
      guard w > 0, h > 0 else { return nil }
      videoSize = (Int(w), Int(h))
    }
    let w = min(width, videoSize.w)
    let h = max(2, Int((Double(w) * Double(videoSize.h) / Double(videoSize.w)).rounded()))

    CGLLockContext(gl); CGLSetCurrentContext(gl)
    defer { CGLSetCurrentContext(nil); CGLUnlockContext(gl) }
    ensureFBO(w: w, h: h)
    var target = mpv_opengl_fbo(fbo: Int32(fbo), w: Int32(w), h: Int32(h), internal_format: Int32(GL_RGBA8))
    var flip: CInt = 0
    var block: CInt = 0
    withUnsafeMutablePointer(to: &target) { target in
      withUnsafeMutablePointer(to: &flip) { flip in
        withUnsafeMutablePointer(to: &block) { block in
          var params = [
            mpv_render_param(type: MPV_RENDER_PARAM_OPENGL_FBO, data: .init(target)),
            mpv_render_param(type: MPV_RENDER_PARAM_FLIP_Y, data: .init(flip)),
            mpv_render_param(type: MPV_RENDER_PARAM_BLOCK_FOR_TARGET_TIME, data: .init(block)),
            mpv_render_param(),
          ]
          _ = mpv_render_context_render(renderContext, &params)
        }
      }
    }
    // FLIP_Y = 0 leaves row 0 at the top of the read-back buffer's memory... OpenGL reads bottom
    // row first, and mpv (no flip) draws the picture upside down for a default framebuffer, so
    // the rows arrive top first.
    let rowBytes = w * 4
    guard let data = CFDataCreateMutable(nil, rowBytes * h) else { return nil }
    CFDataSetLength(data, rowBytes * h)
    glBindFramebuffer(GLenum(GL_FRAMEBUFFER), fbo)
    glPixelStorei(GLenum(GL_PACK_ALIGNMENT), 4)
    glReadPixels(0, 0, GLsizei(w), GLsizei(h), GLenum(GL_BGRA), GLenum(GL_UNSIGNED_INT_8_8_8_8_REV),
                 CFDataGetMutableBytePtr(data))
    glBindFramebuffer(GLenum(GL_FRAMEBUFFER), 0)
    while glGetError() != GLenum(GL_NO_ERROR) {}
    guard let provider = CGDataProvider(data: data) else { return nil }
    let info = CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue)
    return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: rowBytes,
                   space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info, provider: provider,
                   decode: nil, shouldInterpolate: true, intent: .defaultIntent)
  }

  private func drainSignal() {
    while frameSignal.wait(timeout: .now()) == .success {}
    if let renderContext { _ = mpv_render_context_update(renderContext) }
  }

  private func command(_ args: [String]) {
    var cargs = args.map { strdup($0) } + [nil]
    defer { cargs.forEach { free($0) } }
    cargs.withUnsafeMutableBufferPointer { buf in
      buf.withMemoryRebound(to: UnsafePointer<CChar>?.self) { p in
        _ = mpv_command_async(mpv, 0, p.baseAddress)
      }
    }
  }

  /// Read mpv events until `wanted` arrives. False on timeout, end of file with an error, or shutdown.
  private func waitFor(_ wanted: mpv_event_id, timeout: Double) -> Bool {
    let deadline = CACurrentMediaTime() + timeout
    while true {
      let left = deadline - CACurrentMediaTime()
      guard left > 0, let event = mpv_wait_event(mpv, left) else { return false }
      let id = event.pointee.event_id
      if id == wanted { return true }
      if id == MPV_EVENT_SHUTDOWN { return false }
      if id == MPV_EVENT_END_FILE, !loaded {
        // The file failed to open.
        return false
      }
    }
  }
}

private func isaPreviewGLFunc(_ ctx: UnsafeMutableRawPointer?, _ name: UnsafePointer<Int8>?) -> UnsafeMutableRawPointer? {
  let symbol = CFStringCreateWithCString(kCFAllocatorDefault, name, kCFStringEncodingASCII)
  return CFBundleGetFunctionPointerForName(CFBundleGetBundleWithIdentifier("com.apple.opengl" as CFString), symbol)
}
