// Real mouse for the tests: move to a point, wait, click (Quartz coordinates, top-left origin).
//   ./click <x> <y> [move-only]
import CoreGraphics
import Foundation
let a = CommandLine.arguments
let p = CGPoint(x: Double(a[1])!, y: Double(a[2])!)
let src = CGEventSource(stateID: .hidSystemState)
// Glide in so the control bar sees the mouse arrive.
let start = CGPoint(x: p.x, y: p.y - 120)
for i in 0...12 {
  let q = CGPoint(x: p.x, y: start.y + (p.y - start.y) * Double(i) / 12)
  CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: q, mouseButton: .left)?.post(tap: .cghidEventTap)
  usleep(15000)
}
if a.count > 3 { exit(0) }
usleep(400000)
CGEvent(mouseEventSource: src, mouseType: .leftMouseDown, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
usleep(60000)
CGEvent(mouseEventSource: src, mouseType: .leftMouseUp, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
