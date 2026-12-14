// Prints the titled windows of a process: swiftc -O -o /tmp/isa-windowtitles windowtitles.swift; /tmp/isa-windowtitles <pid>
import CoreGraphics
let pid = Int(CommandLine.arguments[1])!
let l = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as! [[String: Any]]
for w in l where (w["kCGWindowOwnerPID"] as? Int) == pid {
  let n = w["kCGWindowName"] as? String ?? ""
  if !n.isEmpty { print("  window:", n.prefix(40), "onscreen:", w["kCGWindowIsOnscreen"] ?? 0) }
}
