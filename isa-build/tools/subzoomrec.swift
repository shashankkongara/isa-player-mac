// Records one window (display composite, like zoomrec ISA_ZOOMREC_DISPLAY=1) while the zoom runs and
// prints, for every new frame, the box of the subtitle's white letters in the lower 22% (middle 40%) of the
// window (pixels brighter than 230 in all channels): while zooming the subtitle must keep its size
// and place. Use it on a dark scene with a subtitle on screen. The summary gives the largest change
// of the box against the first frame, and the picture's moving bottom edge for reference.
//
//   swift isa-build/tools/subzoomrec.swift <window-id> <seconds> <out-dir>
import AppKit
import CoreMedia
import ScreenCaptureKit

let args = CommandLine.arguments
let windowID = CGWindowID(UInt32(args[1])!)
let seconds = Double(args[2])!
let out = URL(fileURLWithPath: args[3])
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

final class Recorder: NSObject, SCStreamOutput {
  var rows: [(Double, Int, Int, Int)] = []   // time, x0, x1, y0*100000+y1
  let start = Date()
  var index = 0
  func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
    guard type == .screen, let px = CMSampleBufferGetImageBuffer(sample) else { return }
    // Only frames with new content (ScreenCaptureKit also sends idle repeats).
    if let att = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
       let raw = att.first?[.status] as? Int, SCFrameStatus(rawValue: raw) != .complete, SCFrameStatus(rawValue: raw) != .idle { return }
    CVPixelBufferLockBaseAddress(px, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(px, .readOnly) }
    let w = CVPixelBufferGetWidth(px), h = CVPixelBufferGetHeight(px), row = CVPixelBufferGetBytesPerRow(px)
    let base = CVPixelBufferGetBaseAddress(px)!.assumingMemoryBound(to: UInt8.self)
    var x0 = w, x1 = -1, y0 = h, y1 = -1
    for y in stride(from: h * 78 / 100, to: h, by: 1) {
      for x in stride(from: w * 30 / 100, to: w * 70 / 100, by: 1) {
        let p = base + y * row + x * 4
        if p[0] > 230 && p[1] > 230 && p[2] > 230 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) }
      }
    }
    let top = x0, bottom = x1, sum = y0 * 100000 + y1
    rows.append((Date().timeIntervalSince(start), top, bottom, sum))
    if index % 3 == 0 {
      let rep = NSBitmapImageRep(ciImage: CIImage(cvPixelBuffer: px))
      try? rep.representation(using: .jpeg, properties: [.compressionFactor: 0.5])?
        .write(to: out.appendingPathComponent(String(format: "f%04d.jpg", index)))
    }
    index += 1
  }
}

_ = NSApplication.shared
let recorder = Recorder()
let sem = DispatchSemaphore(value: 0)
Task {
  do {
    let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
    guard let window = content.windows.first(where: { $0.windowID == windowID }) else { print("window \(windowID) not found"); exit(1) }
    let config = SCStreamConfiguration()
    config.width = Int(window.frame.width); config.height = Int(window.frame.height)
    // ISA_ZOOMREC_DISPLAY=1: record what the display shows (WindowServer's composite), cut to the
    // window, instead of the window's own layers.
    var filter = SCContentFilter(desktopIndependentWindow: window)
    if ProcessInfo.processInfo.environment["ISA_ZOOMREC_DISPLAY"] == "1",
       let display = content.displays.first(where: { $0.frame.contains(CGPoint(x: window.frame.midX, y: window.frame.midY)) }) {
      filter = SCContentFilter(display: display, including: [window])
      config.sourceRect = CGRect(x: window.frame.minX - display.frame.minX, y: window.frame.minY - display.frame.minY,
                                 width: window.frame.width, height: window.frame.height)
    }
    config.minimumFrameInterval = CMTime(value: 1, timescale: 120)
    config.pixelFormat = kCVPixelFormatType_32BGRA
    config.showsCursor = false
    let stream = SCStream(filter: filter, configuration: config, delegate: nil)
    try stream.addStreamOutput(recorder, type: .screen, sampleHandlerQueue: DispatchQueue(label: "rec"))
    try await stream.startCapture()
    try await Task.sleep(nanoseconds: UInt64(seconds * 1e9))
    try await stream.stopCapture()
  } catch { print("error: \(error)") }
  sem.signal()
}
sem.wait()
let r = recorder.rows
var worst = (0, 0, 0, 0)
let f = r.first { $0.2 >= 0 }
for (i, x) in r.enumerated() {
  let y0 = x.3 / 100000, y1 = x.3 % 100000
  print(String(format: "%4d %6.3f x %5d-%5d y %5d-%5d  w %4d h %4d", i, x.0, x.1, x.2, y0, y1, x.2 - x.1, y1 - y0))
  if let f, x.2 >= 0 {
    let fy0 = f.3 / 100000, fy1 = f.3 % 100000
    worst = (max(worst.0, abs((x.2 - x.1) - (f.2 - f.1))), max(worst.1, abs(y1 - fy1)), max(worst.2, abs(x.1 - f.1)), worst.3)
  } else { worst.3 += 1 }
}
print("frames \(r.count): biggest change of width \(worst.0) px, bottom \(worst.1) px, left \(worst.2) px; no subtitle in \(worst.3)")
