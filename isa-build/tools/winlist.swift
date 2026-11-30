// Lists on-screen windows of a process: id, layer, size, name.  swift winlist.swift <pid>
import CoreGraphics
import Foundation

let pid = Int(CommandLine.arguments.dropFirst().first ?? "") ?? 0
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
for w in list where (w[kCGWindowOwnerPID as String] as? Int) == pid {
  let b = w[kCGWindowBounds as String] as? [String: Double] ?? [:]
  print(w[kCGWindowNumber as String] ?? 0, w[kCGWindowLayer as String] ?? 0,
        Int(b["Width"] ?? 0), Int(b["Height"] ?? 0), w[kCGWindowName as String] ?? "",
        "at", Int(b["X"] ?? 0), Int(b["Y"] ?? 0))
}
