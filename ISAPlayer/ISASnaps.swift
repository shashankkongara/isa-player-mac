//
//  ISASnaps.swift
//  ISA Player
//
//  Test tool: `ISA_SNAPS=<folder> [ISA_SNAPS_THEMES=gr,dd] [ISA_SNAPS_ONLY=name,…] [ISA_SNAPS_WIDTHS=760,1240] "<test copy>/Contents/MacOS/ISA Player"` draws every
//  Settings page, window, side panel and menu into PNG files and quits. No window comes on screen.
//

import Cocoa

enum ISASnaps {
  private static let env = ProcessInfo.processInfo.environment
  /// Only copies with their own settings: this changes the theme setting.
  static let folder = Bundle.main.bundleIdentifier == "com.isaplayer.app" ? nil : env["ISA_SNAPS"]

  static func startIfWanted() {
    guard let folder else { return }
    NSApp.setActivationPolicy(.prohibited)
    try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    // Not from the main queue: its other work must go on while this waits.
    Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in run() }
  }

  private static func wait(_ t: TimeInterval) { RunLoop.main.run(until: Date(timeIntervalSinceNow: t)) }

  private static func save(_ v: NSView, _ name: String) {
    v.layoutSubtreeIfNeeded()
    guard v.bounds.width > 1, v.bounds.height > 1 else { print("SNAP empty", name); return }
    let k: CGFloat = 1.25
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(v.bounds.width * k), pixelsHigh: Int(v.bounds.height * k), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                     isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
    rep.size = v.bounds.size
    let under = v.window.map { $0.backgroundColor ?? .black } ?? .black
    v.cacheDisplay(in: v.bounds, to: rep)
    let out = NSImage(size: v.bounds.size, flipped: false) { r in under.setFill(); r.fill(); rep.draw(in: r); return true }
    guard let cg = out.cgImage(forProposedRect: nil, context: nil, hints: [.ctm: NSAffineTransform(transform: AffineTransform(scale: k))]) else { return }
    try? NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder! + "/" + name + ".png"))
  }

  private static func run() {
    let was = ISATheme.character, only = env["ISA_SNAPS_ONLY"]?.split(separator: ",").map(String.init)
    func wants(_ n: String) -> Bool { only?.contains(n) ?? true }
    let app = AppDelegate.shared
    let widths = env["ISA_SNAPS_WIDTHS"]?.split(separator: ",").compactMap { Double($0).map { CGFloat($0) } } ?? [1240]
    for t in (env["ISA_SNAPS_THEMES"] ?? "gr").split(separator: ",") {
      ISATheme.character = ISACharacter(rawValue: String(t))
      let s = SettingsWindow.default
      for p in s.pages where wants(p.identifier) {
        s.navigateTo(page: p.identifier)
        for wide in widths {
          s.setFrame(NSRect(x: 0, y: 0, width: wide, height: 900), display: false)
          ISASkin.paint(s)
          wait(0.25)
          s.layoutIfNeeded()
          let tall = min(2600, max(700, (s.isaContentScroll?.documentView?.frame.height ?? 800) + 70))
          s.setFrame(NSRect(x: 0, y: 0, width: wide, height: tall), display: false)
          wait(p.identifier == "theme" || p.identifier == "appicon" ? 1 : 0.15)
          save(s.contentView!.superview ?? s.contentView!, "\(t)-settings-\(p.identifier)" + (widths.count > 1 ? "-\(Int(wide))" : ""))
        }
      }
      let windows: [(String, () -> NSWindow?)] = [("welcome", { let c = PlayerCore.first.initialWindow!; if !c.loaded { c.createWindow() }; return c.window }), ("history", { app.historyWindow.window }), ("inspector", { app.inspector.window }), ("log", { app.logWindow.window }),
        ("url", { app.openURLWindow.window }), ("filters", { app.vfWindow.window }), ("about", { app.aboutWindow.window }), ("font", { app.fontPicker.window })]
      for (n, make) in windows where wants(n) {
        guard let w = make() else { print("SNAP none", n); continue }
        ISASkin.paint(w)
        wait(0.2)
        save(w.contentView!.superview ?? w.contentView!, "\(t)-window-\(n)")
      }
      if wants("side") {
        let mw = PlayerCore.first.mainWindow!
        _ = mw.window
        let bars = mw.sidebars
        for (n, vc) in [("quick", bars.quickSettingView), ("playlist", bars.playlistView), ("plugins", bars.pluginView)] as [(String, SidebarViewController)] {
          for (i, tab) in vc.allTabs.enumerated() {
            let box = SideBarContainer(mainWindow: mw, isLeading: true), w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 760), styleMask: .borderless, backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.backgroundColor = .darkGray
            box.setContent(vc.view)
            w.contentView!.addSubview(box)
            box.padding(.all(8))
            vc.switchToTab(tab)
            wait(0.15)
            save(w.contentView!, "\(t)-side-\(n)-\(i)")
            vc.view.removeFromSuperview()
          }
        }
      }
      if wants("player"), let mw = PlayerCore.first.mainWindow, let w = mw.window, let cv = w.contentView {
        w.setFrame(NSRect(x: 0, y: 0, width: 1280, height: 720), display: false)
        wait(0.4)
        mw.osdView.updateViews(fromMessage: .volume(60.0), player: mw.player)
        mw.osdView.alphaValue = 1
        mw.osdView.isHidden = false
        if let bar = mw.isaControlBar {
          bar.openAssistant()
          wait(0.8)
          save(cv, "\(t)-player-isa")
          bar.assistantPanel?.showSettings(true)
          wait(0.6)
          save(cv, "\(t)-player-isasettings")
          bar.assistantPanel?.showSettings(false)
          bar.assistantPanel?.showHistory(true)
          wait(0.6)
          save(cv, "\(t)-player-isahistory")
          bar.closeAssistant()
        } else { print("SNAP no bar") }
        mw.osdView.isHidden = true
      }
      if wants("style"), let w = ISASubtitleStylePanel.shared.windowForTest() {
        ISASkin.paint(w)
        wait(0.4)
        save(w.contentView!.superview ?? w.contentView!, "\(t)-window-style")
      }
      if wants("panel") {
        let host = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 620), styleMask: .borderless, backing: .buffered, defer: false)
        host.isReleasedWhenClosed = false
        host.backgroundColor = ISABarPalette.hex(0x39435C)
        let items: [ISAMenuPanel.Section] = [.init(items: [.init(title: "Off"), .init(title: "English", detail: "SubRip · in the film", checked: true), .init(title: "Japanese", detail: "PGS · in the film")]),
          .init(title: "Size and timing", items: [.init(title: "Size", value: "100%", stepper: ({}, {})), .init(title: "Delay", value: "+0.2 s", stepper: ({}, {})), .init(title: "Zoom", value: "120%", slider: .init(value: 0.4, range: 0...1, text: { "\($0)" }, changed: { _ in }))]),
          .init(title: "More", items: [.init(title: "Find subtitles online", symbol: "magnifyingglass"), .init(title: "Subtitle style", symbol: "textformat")])]
        let p = ISAMenuPanel(title: "Subtitles", sections: items, scale: 1), b = NSView(frame: NSRect(x: 180, y: 20, width: 90, height: 40))
        host.contentView!.addSubview(b)
        p.show(in: host.contentView!, above: b) { _ in 60 }
        let m = NSMenu()
        for x in ["Play next", "Add to playlist", "-", "Speed", "Rename…", "Remove"] { m.addItem(x == "-" ? .separator() : NSMenuItem(title: x, action: x == "Rename…" ? nil : #selector(NSResponder.selectAll(_:)), keyEquivalent: x == "Remove" ? "\u{8}" : "")) }
        m.autoenablesItems = false
        m.items[4].isEnabled = false
        m.items[0].state = .on
        m.items[3].submenu = NSMenu()
        let l = ISAMenuList.preview(m, lit: m.items[1])
        l.setFrameOrigin(NSPoint(x: 500, y: 250))
        host.contentView!.addSubview(l)
        wait(0.6)
        save(host.contentView!, "\(t)-panel")
        p.close(animated: false)
      }
    }
    ISATheme.character = was
    print("SNAP done")
    exit(0)
  }
}
