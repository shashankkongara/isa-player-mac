// r <out dir> <scale> then jobs "gr|dd|im|none:layout:key:seconds[:fx]" ; renders the real bar offscreen
import Cocoa
import Metal
enum ISAAssistant { static let displayName = "ISA" }
final class App: NSApplication { override func reportException(_ e: NSException) { print("EXC", e.reason ?? ""); fflush(stdout) } }
_ = App.shared; NSApp.setActivationPolicy(.prohibited)
let a = CommandLine.arguments, out = a[1], W = ProcessInfo.processInfo.environment["W"].flatMap(Double.init) ?? 1512.0, sc = Double(a[2])!
UserDefaults.standard.removePersistentDomain(forName: ProcessInfo.processInfo.processName)
let H = ProcessInfo.processInfo.environment["H"].flatMap(Double.init) ?? 210.0, jobs = Array(a.dropFirst(3))
let sheet = CGContext(data: nil, width: Int(W * sc), height: Int(H * sc) * jobs.count, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
var ready = false
ISAThemeView.build { ISAThemeView.build(.im) { ready = true } }
while !ready { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
for (row, job) in jobs.enumerated() {
  let p = job.split(separator: ":").map(String.init)
  let ch = ISACharacter(rawValue: p[0]), lay = ISABarLayout(rawValue: p[1])!
  ISATheme.character = ch
  if let ch, let n = ProcessInfo.processInfo.environment["PRESET"].flatMap(Int.init) { ISATheme.edit(ch) { $0.apply(ch.presets[n]) } }
  if let ch, p.count > 4, let fx = Int(p[4]) { for k in ISAThemeKey.allCases where p[2] == "all" ? k.isButton : k.rawValue == p[2] { ISATheme.edit(ch, k) { $0.fx = fx } } }
  let face = ISABarFace(design: lay, style: ISABarDesign.style(lay))
  let h = H
  let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: W, height: h), styleMask: .borderless, backing: .buffered, defer: false)
  let root = NSView(frame: NSRect(x: 0, y: 0, width: W, height: h)); root.wantsLayer = true
  let sky = CAGradientLayer(); sky.frame = root.bounds
  sky.colors = [0x1C2B4A, 0x50567E, 0xC98A6B].map { ISABarPalette.hex($0).cgColor }; sky.startPoint = CGPoint(x: 0.5, y: 1); sky.endPoint = CGPoint(x: 0.5, y: 0)
  root.layer!.addSublayer(sky)
  win.contentView = root
  face.frame = root.bounds
  root.addSubview(face)
  var s = ISABarFace.State()
  s.paused = ProcessInfo.processInfo.environment["PAUSED"] != nil; s.position = 0.38; s.buffered = 0.5; s.chapters = [0, 0.16, 0.33, 0.56, 0.78]; s.elapsed = "42:10"; s.remaining = "-1:08:35"; s.audioName = "English"
  s.title = "The Long Way Home"; s.subtitle = "Harbour Lights · Season 1 · Episode 8"; s.badges = ["4K", "DOLBY VISION", "5.1"]; s.endsAt = "Ends at 9:42 PM"
  face.show(s)
  RunLoop.main.run(until: Date().addingTimeInterval(0.35))
  root.layoutSubtreeIfNeeded(); face.themeView?.layoutSubtreeIfNeeded()
  if let v = face.themeView {
    v.advance(2)
    if p[2] == "all" { for k in ISAThemeKey.allCases where k.isButton { face.previewTheme(k) } }
    else if let k = ISAThemeKey(rawValue: p[2]) { k == .seek ? v.engine.set(position: 0.72) : k == .volS ? v.engine.set(volume: 0.3) : face.previewTheme(k) }
    v.advance(Double(p[3])!)
    var g = 99.0
    for _ in 0..<40 { _ = v.snapshot(); g = min(g, v.gpuTime) }
    let img = v.snapshot()!
    print(job, "gpu ms", (g * 100).rounded() / 100, "view", v.frame, "unit", v.unit, "particles", v.engine.particles.count)
    v.layer!.sublayers?.forEach { $0.isHidden = true }
    let l = CALayer(); l.frame = v.bounds; l.contents = img; v.layer!.addSublayer(l)
  }
  win.displayIfNeeded()
  CATransaction.flush()
  sheet.saveGState()
  sheet.translateBy(x: 0, y: Double(Int(H * sc) * (jobs.count - 1 - row)))
  sheet.scaleBy(x: sc, y: sc)
  sheet.clip(to: CGRect(x: 0, y: 0, width: W, height: H))
  root.layer!.render(in: sheet)
  sheet.restoreGState()
}
try! NSBitmapImageRep(cgImage: sheet.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
