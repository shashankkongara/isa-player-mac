// Records one window at 60 fps with ScreenCaptureKit (works even if the window is covered) and
// reports per frame how much the picture ABOVE the subtitle band differs from the first frame.
// While paused, that part must never change – any jump is a visible glitch (flash of another frame).
// Also writes a few frames and an .mov-free contact sheet of frames for viewing.
//
//   swift isa-build/tools/winrec.swift <window-id> <seconds> <out-dir>
import AppKit
import CoreMedia
import ScreenCaptureKit

let args = CommandLine.arguments
let windowID = CGWindowID(UInt32(args[1])!)
let seconds = Double(args[2])!
let out = URL(fileURLWithPath: args[3])
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

final class Recorder: NSObject, SCStreamOutput {
  var reference: [UInt8]?
  var index = 0
  var glitches = 0
  var subtitleChanges = 0
  var lastBand: [UInt8]?
  let start = Date()

  func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
    guard type == .screen, let px = CMSampleBufferGetImageBuffer(sample) else { return }
    CVPixelBufferLockBaseAddress(px, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(px, .readOnly) }
    let w = CVPixelBufferGetWidth(px), h = CVPixelBufferGetHeight(px), row = CVPixelBufferGetBytesPerRow(px)
    let base = CVPixelBufferGetBaseAddress(px)!.assumingMemoryBound(to: UInt8.self)
    // Picture sample: rows 25%–60% (below the title bar / OSD, above any subtitle).
    var picture: [UInt8] = []
    for y in stride(from: Int(Double(h) * 0.25), to: Int(Double(h) * 0.6), by: 8) {
      for x in stride(from: 0, to: w, by: 8) { picture.append(base[y * row + x * 4 + 1]) }
    }
    var band: [UInt8] = []
    var bright = 0      // near-white pixels in the band = subtitle text present
    for y in stride(from: Int(Double(h) * 0.75), to: h, by: 4) {
      for x in stride(from: 0, to: w, by: 4) {
        let p = base + y * row + x * 4
        band.append(p[1])
        if p[0] > 240 && p[1] > 240 && p[2] > 240 { bright += 1 }
      }
    }
    if reference == nil { reference = picture }
    let diff = zip(picture, reference!).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) } / max(picture.count, 1)
    let bandDiff = lastBand.map { zip(band, $0).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) } / max(band.count, 1) } ?? 0
    lastBand = band
    if diff > 3 { glitches += 1 }
    if bandDiff > 0 { subtitleChanges += 1 }
    print(String(format: "%4d %6.3f picture-diff %3d subtitle-diff %3d text %5d%@", index, Date().timeIntervalSince(start), diff, bandDiff, bright, diff > 3 ? "  <-- GLITCH" : ""))
    if bandDiff > 0 || diff > 3 {
      let rep = NSBitmapImageRep(ciImage: CIImage(cvPixelBuffer: px))
      try? rep.representation(using: .png, properties: [:])?
        .write(to: out.appendingPathComponent(String(format: "f%04d%@.png", index, diff > 3 ? "-glitch" : "")))
    }
    index += 1
  }
}

_ = NSApplication.shared   // connects to the window server (ScreenCaptureKit needs it)
let recorder = Recorder()
let sem = DispatchSemaphore(value: 0)
Task {
  do {
    let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
    guard let window = content.windows.first(where: { $0.windowID == windowID }) else {
      print("window \(windowID) not found"); exit(1)
    }
    let config = SCStreamConfiguration()
    config.width = Int(window.frame.width)
    config.height = Int(window.frame.height)
    config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
    config.pixelFormat = kCVPixelFormatType_32BGRA
    config.showsCursor = false
    let stream = SCStream(filter: SCContentFilter(desktopIndependentWindow: window), configuration: config, delegate: nil)
    try stream.addStreamOutput(recorder, type: .screen, sampleHandlerQueue: DispatchQueue(label: "rec"))
    try await stream.startCapture()
    try await Task.sleep(nanoseconds: UInt64(seconds * 1e9))
    try await stream.stopCapture()
    print("frames \(recorder.index), glitch frames \(recorder.glitches), subtitle redraws \(recorder.subtitleChanges)")
  } catch {
    print("error: \(error)")
  }
  sem.signal()
}
sem.wait()
