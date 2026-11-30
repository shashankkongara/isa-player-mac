import CoreGraphics
// Prints the window number of the largest on-screen "ISA Player" window (for screencapture -l).
// Usage: winid [pid]  - with a pid, only windows of that process (e.g. a test copy of the app).
let pid = CommandLine.arguments.count > 1 ? Int(CommandLine.arguments[1]) : nil
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]]
let wins = list.filter {
  (($0[kCGWindowOwnerName as String] as? String) ?? "").hasPrefix("ISA Player") && ($0[kCGWindowLayer as String] as? Int) == 0
    && (pid == nil || ($0[kCGWindowOwnerPID as String] as? Int) == pid)
}
let best = wins.max { a, b in
  let ra = a[kCGWindowBounds as String] as! [String: Double], rb = b[kCGWindowBounds as String] as! [String: Double]
  return ra["Width"]! * ra["Height"]! < rb["Width"]! * rb["Height"]!
}
if let w = best { print(w[kCGWindowNumber as String] as! Int) }
