import Cocoa
enum ISAAssistant { static let displayName = "ISA" }
enum ISACenterControls { static var skipSeconds = 15.0 }
class PlayerWindowController: NSWindowController {}
class SettingsWindow: NSWindow { func tintSidebar() {} }
extension NSImage { func tinted(_ c: NSColor) -> NSImage { self } }
_ = NSApplication.shared; NSApp.setActivationPolicy(.prohibited)
ISASkin.install(); ISATheme.character = .gr
let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 330), styleMask: [.titled], backing: .buffered, defer: false)
let s = NSStackView(); s.orientation = .vertical; s.spacing = 12; s.frame = w.contentView!.bounds; w.contentView!.addSubview(s)
let sl = NSSlider(value: 0.4, minValue: 0, maxValue: 1, target: nil, action: nil), pu = NSPopUpButton(), b = NSButton(title: "Push", target: nil, action: nil), r = NSButton(title: "Main", target: nil, action: nil)
r.keyEquivalent = "\r"; pu.addItems(withTitles: ["As designed", "Two"]); let sg = NSSegmentedControl(labels: ["A", "Bee", "Sea"], trackingMode: .selectOne, target: nil, action: nil); sg.selectedSegment = 1
let ck = NSButton(checkboxWithTitle: "Check", target: nil, action: nil); ck.state = .on
let sm = NSButton(title: "Small", target: nil, action: nil); sm.controlSize = .small
let sw = ISASwitch(); sw.state = .on
for v in [sl, pu, b, r, sg, ck, sm, sw] as [NSView] { s.addArrangedSubview(v) }
RunLoop.main.run(until: Date().addingTimeInterval(0.3)); w.layoutIfNeeded()
let pre = w.contentView!.bitmapImageRepForCachingDisplay(in: w.contentView!.bounds)!; w.contentView!.cacheDisplay(in: w.contentView!.bounds, to: pre); sl.doubleValue = 0.8
func dump(_ v: NSView, _ d: Int) { print(String(repeating: "  ", count: d), type(of: v), (v as? NSControl)?.cell.map { "\(type(of: $0))" } ?? "", v.frame, "uL", v.wantsUpdateLayer); v.subviews.forEach { dump($0, d + 1) } }
dump(s, 0); let rb = NSButton(radioButtonWithTitle: "r", target: nil, action: nil); for q in [ck, rb] { for n in ["_buttonType", "buttonType", "_isCheckbox", "_isRadio"] { print(n, q.cell!.responds(to: Selector(n)), q.responds(to: Selector(n))) }; print(q.image?.name() ?? "nil", q.imagePosition.rawValue, q.isBordered, q.bezelStyle.rawValue, q.image?.size ?? .zero, q.alternateImage?.name() ?? "nil") }; print(sl.cell!.isOpaque, (sl.cell as! NSSliderCell).knobRect(flipped: true), (sl.cell as! NSSliderCell).barRect(flipped: true))
let v = w.contentView!, rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
v.cacheDisplay(in: v.bounds, to: rep)
let o = NSImage(size: v.bounds.size, flipped: false) { q in ISASkin.page.setFill(); q.fill(); rep.draw(in: q, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: false, hints: nil); return true }
try! NSBitmapImageRep(data: o.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
