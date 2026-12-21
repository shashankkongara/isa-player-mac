// st <out.png> <width> gr|dd|none [title to click]… : the studio page, offscreen
import Cocoa
enum ISAAssistant { static let displayName = "ISA" }
enum ISACenterControls { static var skipSeconds = 15.0 }
class ISAMenuPanel: NSView {}
class SettingsWindow: NSWindow { func tintSidebar() {} }
class PlayerWindowController: NSWindowController {}
extension NSImage { func tinted(_ c: NSColor) -> NSImage { self } }
_ = NSApplication.shared; NSApp.setActivationPolicy(.prohibited)
UserDefaults.standard.removePersistentDomain(forName: ProcessInfo.processInfo.processName)
let a = CommandLine.arguments, W = Double(a[2])!
ISASkin.install()
ISATheme.character = ISACharacter(rawValue: a[3])
var ready = false; ISAThemeView.build { ready = true }
while !ready { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: W + 28, height: 1000), styleMask: [.titled], backing: .buffered, defer: false)
win.isReleasedWhenClosed = false
let root = NSView(frame: NSRect(x: 0, y: 0, width: W + 28, height: 1000)); root.wantsLayer = true
win.contentView = root
let s = ISAThemeStudio()
root.addSubview(s)
NSLayoutConstraint.activate([s.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 14), s.widthAnchor.constraint(equalToConstant: W), s.topAnchor.constraint(equalTo: root.topAnchor, constant: 8)])
func spin(_ t: Double) { let e = Date().addingTimeInterval(t); while Date() < e { root.layoutSubtreeIfNeeded(); RunLoop.main.run(until: Date().addingTimeInterval(0.02)) } }
spin(1.2)
for t in a.dropFirst(4) { print("press", t, s.press(t)); spin(0.8) }
spin(0.6)
let b = s.bounds.insetBy(dx: -14, dy: -8)
func walk(_ v: NSView) { if let t = v as? ISAThemeView { t.advance(2); let i = t.snapshot(); t.layer!.sublayers?.forEach { $0.isHidden = true }; let l = CALayer(); l.frame = t.bounds; l.contents = i; t.layer!.addSublayer(l) }; v.subviews.forEach(walk) }
walk(s)
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(b.width * 1.5), pixelsHigh: Int(b.height * 1.5), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
let c = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
c.scaleBy(x: 1.5, y: 1.5)
c.setFillColor(ISASkin.page.cgColor); c.fill(CGRect(origin: .zero, size: b.size))
c.translateBy(x: 14, y: b.height - 8); c.scaleBy(x: 1, y: -1)
CATransaction.flush()
s.layer!.render(in: c)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[1]))
print(s.bounds.size)
