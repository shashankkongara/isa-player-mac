// Makes ISA Player the default app for every video type it declares (its Info.plist document types),
// or just lists the current default app per type with --check. Audio files keep their current app.
//
//   swift isa-build/tools/setdefault.swift [--check]
//
// Uses NSWorkspace.setDefaultApplication (macOS 12+). The older LSSetDefaultRoleHandlerForContentType
// returns noErr on current macOS but changes nothing.
import AppKit
import UniformTypeIdentifiers

let check = CommandLine.arguments.contains("--check")
guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.isaplayer.app"),
      let info = Bundle(url: appURL)?.infoDictionary,
      let docTypes = info["CFBundleDocumentTypes"] as? [[String: Any]] else {
  print("ISA Player is not installed"); exit(1)
}

// Every file extension in the app's video document types ("Matroska video", "AVI media", "Video file",
// …). Audio-only extensions (mka, wma, ra, m4b), images (gif), playlists and "*" are skipped.
var types = [String: UTType]()
for doc in docTypes {
  let name = (doc["CFBundleTypeName"] as? String ?? "").lowercased()
  guard name.contains("video") || name.contains("media") else { continue }
  for ext in doc["CFBundleTypeExtensions"] as? [String] ?? [] where ext != "*" {
    guard let t = UTType(filenameExtension: ext) else { continue }
    if t.conforms(to: .audio) || t.conforms(to: .image) || t.conforms(to: .playlist) { continue }
    types[ext] = t
  }
}

func currentApp(_ t: UTType) -> String {
  NSWorkspace.shared.urlForApplication(toOpen: t)?.deletingPathExtension().lastPathComponent ?? "none"
}

_ = NSApplication.shared
let sem = DispatchSemaphore(value: 0)
Task {
  var changed = 0, already = 0, failed: [String] = []
  for (ext, t) in types.sorted(by: { $0.key < $1.key }) {
    if check { print(String(format: "%-6@ %@", ext as NSString, currentApp(t) as NSString)); continue }
    if currentApp(t) == "ISA Player" { already += 1; continue }
    do {
      try await NSWorkspace.shared.setDefaultApplication(at: appURL, toOpen: t)
      changed += 1
    } catch {
      failed.append("\(ext): \(error.localizedDescription)")
    }
  }
  if !check {
    print("video types: \(types.count), set now: \(changed), already ISA Player: \(already), failed: \(failed.count)")
    failed.forEach { print("  failed:", $0) }
  }
  sem.signal()
}
sem.wait()
