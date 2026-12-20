// Records a whole display (up to 120 fps) while a command runs: prints the new frames and the gaps between
// them, and saves every frame as <ms>.jpg. Used for full screen in and out. RW=<pixels> sets the width.
// Check first that nobody is watching anything on that display, in a browser too.
//
//   swiftc -O isa-build/tools/fsrec.swift -o fsrec
//   ./fsrec <0 main | 1 other display> <seconds> <out-dir> "<shell command>"
import AppKit
import ScreenCaptureKit
let a = CommandLine.arguments
final class R: NSObject, SCStreamOutput {
  var t: [Double] = [], imgs: [CGImage] = []; var t0 = 0.0
  let ctx = CIContext()
  func stream(_ s: SCStream, didOutputSampleBuffer b: CMSampleBuffer, of type: SCStreamOutputType) {
    guard let px = CMSampleBufferGetImageBuffer(b),
          let att = CMSampleBufferGetSampleAttachmentsArray(b, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
          let raw = att.first?[.status] as? Int, raw == SCFrameStatus.complete.rawValue else { return }
    let time = CMSampleBufferGetPresentationTimeStamp(b).seconds
    let ci = CIImage(cvPixelBuffer: px)
    if let c = ctx.createCGImage(ci, from: ci.extent) { t.append(time); imgs.append(c) }
  }
}
let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
let main = CGMainDisplayID()
let d = content.displays.first { ($0.displayID == main) == (a[1] == "0") }!
let cfg = SCStreamConfiguration()
let WW = Int(ProcessInfo.processInfo.environment["RW"] ?? "600")!; cfg.width = WW; cfg.height = Int(Double(WW) * Double(d.height) / Double(d.width))
cfg.minimumFrameInterval = CMTime(value: 1, timescale: 120); cfg.queueDepth = 8; cfg.showsCursor = false
let r = R()
let s = SCStream(filter: SCContentFilter(display: d, excludingWindows: []), configuration: cfg, delegate: nil)
try s.addStreamOutput(r, type: .screen, sampleHandlerQueue: DispatchQueue(label: "r"))
try await s.startCapture()
try await Task.sleep(nanoseconds: 400_000_000)
let start = CMClockGetTime(CMClockGetHostTimeClock()).seconds
let p = Process(); p.launchPath = "/bin/zsh"; p.arguments = ["-c", a[4]]; try p.run()
try await Task.sleep(nanoseconds: UInt64(Double(a[2])! * 1e9))
try await s.stopCapture()
try? FileManager.default.removeItem(atPath: a[3])
try FileManager.default.createDirectory(atPath: a[3], withIntermediateDirectories: true)
var last = start, gaps: [(Double, Double)] = []
for (i, t) in r.t.enumerated() where t >= start {
  gaps.append((t - start, t - last)); last = t
  let rep = NSBitmapImageRep(cgImage: r.imgs[i])
  try rep.representation(using: .jpeg, properties: [.compressionFactor: 0.7])!.write(to: URL(fileURLWithPath: String(format: "%@/%04d.jpg", a[3], Int((t - start) * 1000))))
}
print("frames", gaps.count, "worst gaps ms (at ms):", gaps.sorted { $0.1 > $1.1 }.prefix(6).map { "\(Int($0.1 * 1000))@\(Int($0.0 * 1000))" }.joined(separator: " "))
