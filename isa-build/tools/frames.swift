// Extracts frames from a recording, cropped to the bottom band (where subtitles are), and
// reports per frame how much "subtitle white" is in the band – a drop to ~0 is a glitch.
//   swift isa-build/tools/frames.swift <movie> <out-dir> [every-n-frames]
import AVFoundation
import AppKit

let args = CommandLine.arguments
let asset = AVURLAsset(url: URL(fileURLWithPath: args[1]))
let out = URL(fileURLWithPath: args[2])
let every = Int(args.count > 3 ? args[3] : "1") ?? 1
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

let reader = try AVAssetReader(asset: asset)
let track = asset.tracks(withMediaType: .video)[0]
let output = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
reader.add(output)
reader.startReading()
var i = 0
while let sample = output.copyNextSampleBuffer(), let px = CMSampleBufferGetImageBuffer(sample) {
  defer { i += 1 }
  let t = CMSampleBufferGetPresentationTimeStamp(sample).seconds
  CVPixelBufferLockBaseAddress(px, .readOnly)
  let w = CVPixelBufferGetWidth(px), h = CVPixelBufferGetHeight(px), row = CVPixelBufferGetBytesPerRow(px)
  let base = CVPixelBufferGetBaseAddress(px)!.assumingMemoryBound(to: UInt8.self)
  // bottom 22% band: count near-white pixels (subtitle text)
  var white = 0
  for y in Int(Double(h) * 0.78)..<h where y % 2 == 0 {
    for x in stride(from: 0, to: w, by: 2) {
      let p = base + y * row + x * 4
      if p[0] > 235 && p[1] > 235 && p[2] > 235 { white += 1 }
    }
  }
  CVPixelBufferUnlockBaseAddress(px, .readOnly)
  print(String(format: "%4d %6.3f %7d", i, t, white))
  if i % every == 0 {
    let ci = CIImage(cvPixelBuffer: px)
    let crop = ci.cropped(to: CGRect(x: 0, y: 0, width: CGFloat(w), height: CGFloat(h) * 0.3))
    let rep = NSBitmapImageRep(ciImage: crop)
    try? rep.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent(String(format: "f%04d.png", i)))
  }
}
