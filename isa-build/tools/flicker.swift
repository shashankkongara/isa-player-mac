// Records one window at 60 fps and looks for flicker: a part of the picture that changes for one to four frames and then goes back.
// Prints each such moment with its place and size. Works for a covered window too.
//
//   swiftc -O isa-build/tools/flicker.swift -o flicker && ./flicker <window-id> <seconds> [<top 0…1> <bottom 0…1> [<folder for pictures>]]
import AppKit
import CoreMedia
import ScreenCaptureKit

let args = CommandLine.arguments
let id = CGWindowID(UInt32(args[1])!), seconds = Double(args[2])!
let top = args.count > 4 ? Double(args[3])! : 0, bottom = args.count > 4 ? Double(args[4])! : 1
let folder = args.count > 5 ? URL(fileURLWithPath: args[5]) : nil
let cell = 24

final class Recorder: NSObject, SCStreamOutput {
  var frames: [[Float]] = [], times: [Double] = [], columns = 0, rows = 0
  var pictures: [Int: NSBitmapImageRep] = [:]
  func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
    guard type == .screen, let px = CMSampleBufferGetImageBuffer(sample) else { return }
    CVPixelBufferLockBaseAddress(px, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(px, .readOnly) }
    let w = CVPixelBufferGetWidth(px), h = CVPixelBufferGetHeight(px), row = CVPixelBufferGetBytesPerRow(px)
    let base = CVPixelBufferGetBaseAddress(px)!.assumingMemoryBound(to: UInt8.self)
    let y0 = Int(Double(h) * top), y1 = Int(Double(h) * bottom)
    columns = w / cell; rows = (y1 - y0) / cell
    var out = [Float](repeating: 0, count: columns * rows)
    for r in 0..<rows { for c in 0..<columns {
      var sum = 0
      for y in stride(from: 0, to: cell, by: 2) { for x in stride(from: 0, to: cell, by: 2) {
        let p = base + (y0 + r * cell + y) * row + (c * cell + x) * 4
        sum += Int(p[0]) + 2 * Int(p[1]) + Int(p[2])
      } }
      out[r * columns + c] = Float(sum) / Float(4 * (cell / 2) * (cell / 2))
    } }
    if folder != nil, frames.count < 700 {
      // A copy at half size: holding on to the recorder's own pictures would stop it.
      let hw = w / 2, hh = (y1 - y0) / 2
      if let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: hw, pixelsHigh: hh, bitsPerSample: 8, samplesPerPixel: 3, hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: hw * 3, bitsPerPixel: 24), let d = rep.bitmapData {
        for y in 0..<hh { for x in 0..<hw { let p = base + (y0 + y * 2) * row + x * 8, q = d + y * hw * 3 + x * 3; q[0] = p[2]; q[1] = p[1]; q[2] = p[0] } }
        pictures[frames.count] = rep
      }
    }
    frames.append(out)
    times.append(CMSampleBufferGetPresentationTimeStamp(sample).seconds)
  }
  func report() {
    guard frames.count > 8 else { print("only \(frames.count) frames: nothing moved"); return }
    var found = 0
    var t = 1
    while t < frames.count - 5 {
      var cells: [Int] = [], most: Float = 0, back = 1
      for i in frames[0].indices {
        let a = frames[t - 1][i], jump = frames[t][i] - a
        guard abs(jump) > 10 else { continue }
        for n in 1...4 where abs(frames[t + n][i] - a) < abs(jump) * 0.3 { cells.append(i); most = max(most, abs(jump)); back = max(back, n); break }
      }
      if cells.count >= 2 {
        found += 1
        let xs = cells.map { $0 % columns * cell }, ys = cells.map { $0 / columns * cell }
        print(String(format: "%.2f s: %d cells, up to %.0f levels, x %d-%d y %d-%d, %d frames", times[t] - times[0], cells.count, most, xs.min()!, xs.max()! + cell, ys.min()!, ys.max()! + cell, back))
        if let folder, found <= 6 { for k in -1...back { if let p = pictures[t + k] { try? p.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent(String(format: "%02d_%d.png", found, k + 1))) } } }
        t += back
      }
      t += 1
    }
    print("\(frames.count) frames, \(found) flickers")
  }
}

_ = NSApplication.shared
let recorder = Recorder(), done = DispatchSemaphore(value: 0)
Task {
  do {
    guard let window = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false).windows.first(where: { $0.windowID == id }) else { print("no such window"); exit(1) }
    let c = SCStreamConfiguration()
    c.width = Int(window.frame.width); c.height = Int(window.frame.height)
    c.minimumFrameInterval = CMTime(value: 1, timescale: 60)
    c.pixelFormat = kCVPixelFormatType_32BGRA
    c.showsCursor = false
    c.queueDepth = 8
    let s = SCStream(filter: SCContentFilter(desktopIndependentWindow: window), configuration: c, delegate: nil)
    try s.addStreamOutput(recorder, type: .screen, sampleHandlerQueue: DispatchQueue(label: "rec"))
    try await s.startCapture()
    try await Task.sleep(nanoseconds: UInt64(seconds * 1e9))
    try await s.stopCapture()
    recorder.report()
  } catch { print("error: \(error)") }
  done.signal()
}
done.wait()
