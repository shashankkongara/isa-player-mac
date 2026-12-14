// Records one window at 60 fps with ScreenCaptureKit while the black bar zoom runs and prints, for
// every captured frame, where the picture's top and bottom edges are. Flags frames that are black,
// that jump back against the zoom's direction, or that leap more than a fifth of the total move.
//
//   swift isa-build/tools/zoomrec.swift <window-id> <seconds> <out-dir>
import AppKit
import CoreMedia
import ScreenCaptureKit

let args = CommandLine.arguments
let windowID = CGWindowID(UInt32(args[1])!)
let seconds = Double(args[2])!
let out = URL(fileURLWithPath: args[3])
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

final class Recorder: NSObject, SCStreamOutput {
  var rows: [(Double, Int, Int, Int)] = []   // time, top, bottom, mean brightness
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
    // A row is picture if more than 2% of its sampled pixels are brighter than 24.
    func isPicture(_ y: Int) -> Bool {
      var n = 0, c = 0
      for x in stride(from: w * 3 / 10, to: w * 7 / 10, by: 4) {
        let p = base + y * row + x * 4
        if max(p[0], p[1], p[2]) > 24 { n += 1 }
        c += 1
      }
      return n * 50 > c
    }
    var top = -1, bottom = -1, sum = 0, cnt = 0
    for y in 0..<h where isPicture(y) { top = y; break }
    if top >= 0 { for y in stride(from: h - 1, through: top, by: -1) where isPicture(y) { bottom = y; break } }
    for y in stride(from: 0, to: h, by: 16) { for x in stride(from: 0, to: w, by: 16) { sum += Int(base[y * row + x * 4 + 1]); cnt += 1 } }
    rows.append((Date().timeIntervalSince(start), top, bottom, sum / max(cnt, 1)))
    if index % 4 == 0 || top < 0 {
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
for (i, x) in r.enumerated() { print(String(format: "%4d %6.3f top %5d bottom %5d height %5d bright %3d", i, x.0, x.1, x.2, x.1 < 0 ? 0 : x.2 - x.1 + 1, x.3)) }
// Analysis of the move.
// The bottom edge (the top can be covered by the title bar or a message).
let hs = r.map { $0.1 < 0 ? 0 : $0.2 + 1 }
if let first = hs.first, let last = hs.last, abs(last - first) > 4 {
  let dir = last > first ? 1 : -1, total = abs(last - first)
  var back = 0, leaps = 0, black = 0, steps: [Int] = []
  for i in 1..<hs.count {
    if hs[i] == 0 { black += 1; continue }
    let d = (hs[i] - hs[i - 1]) * dir
    if d < -3 { back += 1 }
    if d > total / 5 { leaps += 1 }
    if d > 2 { steps.append(d) }
  }
  let moving = (1..<hs.count).filter { abs(hs[$0] - hs[$0 - 1]) > 2 }
  let span = moving.isEmpty ? 0 : r[moving.last!].0 - r[moving.first! - 1].0
  print("move \(first)->\(last) px, \(moving.count) moving frames over \(String(format: "%.2f", span)) s, first steps \(steps.prefix(4)), biggest \(steps.max() ?? 0), backward \(back), leaps>20% \(leaps), black \(black)")
} else { print("no move") }
