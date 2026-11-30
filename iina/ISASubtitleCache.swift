//
//  ISASubtitleCache.swift
//  ISA Player
//
//  "Clear Saved Subtitles": deletes every generated and downloaded subtitle the app keeps in
//  ~/Library/Caches/<bundle id>/ (auto-subtitles/ and subtitlecat/). They can always be generated
//  or downloaded again. Offered in the Subtitles menu and in a menu bar icon (top right).
//

import Cocoa

enum ISASubtitleCache {
  static var folders: [URL] {
    let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
      .appendingPathComponent(Bundle.main.bundleIdentifier ?? "com.isaplayer.app", isDirectory: true)
    return ["auto-subtitles", "subtitlecat"].map { caches.appendingPathComponent($0, isDirectory: true) }
  }

  /// Total bytes and number of subtitle files.
  static func usage() -> (bytes: Int64, files: Int) {
    var bytes: Int64 = 0, files = 0
    for folder in folders {
      guard let e = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) else { continue }
      for case let url as URL in e {
        let v = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard v?.isRegularFile == true else { continue }
        bytes += Int64(v?.fileSize ?? 0)
        if url.pathExtension == "srt" { files += 1 }
      }
    }
    return (bytes, files)
  }

  static func formatted(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
  }

  /// Stops any generation, forgets what open players hold in memory, deletes the folders.
  @discardableResult
  static func clear() -> (bytes: Int64, files: Int) {
    let before = usage()
    PlayerCore.playerCores.forEach { $0.isaAutoSubtitles.forgetSaved() }
    for folder in folders { try? FileManager.default.removeItem(at: folder) }
    isaAutoLog("cleared saved subtitles: \(before.files) files, \(before.bytes) bytes")
    let message = before.files == 0 ? "No saved subtitles to clear"
      : "Cleared \(before.files) saved subtitle\(before.files == 1 ? "" : "s") (\(formatted(before.bytes)))"
    PlayerCore.playerCores.filter { $0.info.state.active }.forEach { $0.sendOSD(.custom(message)) }
    return before
  }

  static var menuTitle: String {
    let u = usage()
    return u.files == 0 ? "Clear Saved Subtitles" : "Clear Saved Subtitles (\(u.files) · \(formatted(u.bytes)))"
  }
}

/// Menu bar icon (top right) for ISA Player.
final class ISAStatusMenu: NSObject, NSMenuDelegate {
  static let shared = ISAStatusMenu()
  private var item: NSStatusItem?
  private let clearItem = NSMenuItem(title: "Clear Saved Subtitles", action: #selector(clear(_:)), keyEquivalent: "")

  func install() {
    guard item == nil else { return }
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let image = NSImage(systemSymbolName: "captions.bubble", accessibilityDescription: "ISA Player")
    image?.isTemplate = true
    item.button?.image = image
    item.button?.toolTip = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
    let menu = NSMenu()
    menu.delegate = self
    let header = NSMenuItem(title: item.button?.toolTip ?? "ISA Player", action: nil, keyEquivalent: "")
    header.isEnabled = false
    menu.addItem(header)
    menu.addItem(.separator())
    clearItem.target = self
    menu.addItem(clearItem)
    let show = NSMenuItem(title: "Show Subtitles Folder", action: #selector(showFolder(_:)), keyEquivalent: "")
    show.target = self
    menu.addItem(show)
    item.menu = menu
    self.item = item
  }

  func menuWillOpen(_ menu: NSMenu) {
    clearItem.title = ISASubtitleCache.menuTitle
  }

  @objc func clear(_ sender: Any?) {
    ISASubtitleCache.clear()
  }

  @objc func showFolder(_ sender: Any?) {
    let folder = ISASubtitleCache.folders[0].deletingLastPathComponent()
    NSWorkspace.shared.open(folder)
  }
}
