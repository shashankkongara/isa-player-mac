//
//  ISAFavoriteScenes.swift
//  ISA Player
//
//  Marking favorite scenes in the film that is playing: keys, commands, messages on the picture, and the
//  list panel. Where the scenes are kept: ISASceneStore. How they look on the seek bar: ISABarSlider.
//
//  Marking never pauses the film or moves it.
//

import Cocoa

// MARK: - Commands and keys

enum ISASceneAction: String, CaseIterable {
  case start, end, quick, next, previous, list

  /// In Playback > Favorite Scenes and Quick settings.
  var name: String {
    switch self {
    case .start: "Start a scene"
    case .end: "End the scene"
    case .quick: "Mark the last \(Int(ISASceneMarks.quickSeconds)) seconds"
    case .next: "Next scene"
    case .previous: "Previous scene"
    case .list: "Show the scenes"
    }
  }

  fileprivate var defaultKey: String {
    switch self {
    case .start: "["
    case .end: "]"
    case .quick: "k"
    case .next: "Alt+]"
    case .previous: "Alt+["
    case .list: "Alt+k"
    }
  }
  private var setting: String { "isaSceneKey." + rawValue }

  /// The key chosen in Quick settings, nil when there is none.
  private var ownKey: String? { UserDefaults.standard.string(forKey: setting) }
  /// mpv key name, like the zoom keys (ISAZoomKeys).
  var key: String { ownKey ?? defaultKey }
  /// A standard key that the user's key bindings use for something else is left to them.
  var isTaken: Bool { ownKey == nil && PlayerCore.keyBindings[defaultKey] != nil }
  /// As shown to the user, nil when the key does something else.
  var shownKey: String? { isTaken ? nil : ISAZoomKeys.display(key) }

  /// A key belongs to one action: another one that had it takes this one's.
  func setKey(_ new: String) {
    let old = key
    guard new != old || isTaken else { return }
    for other in Self.allCases where other != self && other.key == new { UserDefaults.standard.set(old, forKey: other.setting) }
    UserDefaults.standard.set(new, forKey: setting)
  }

  static var hasOwnKeys: Bool { allCases.contains { $0.ownKey != nil } }
  static func resetKeys() { allCases.forEach { UserDefaults.standard.removeObject(forKey: $0.setting) } }

  static func action(for event: NSEvent) -> ISASceneAction? {
    let k = ISAZoomKeys.key(for: event)
    guard !k.isEmpty else { return nil }
    return allCases.first { $0.key == k && !$0.isTaken }
  }
}

extension PlayerCore {
  /// A key of the favorite scenes. True when it was one of them.
  func isaHandleSceneKey(_ event: NSEvent) -> Bool {
    guard info.state.active, !isInMiniPlayer, let a = ISASceneAction.action(for: event) else { return false }
    if !event.isARepeat { isaScenes.perform(a) }
    return true
  }
}

// MARK: - Marks of one player

final class ISASceneMarks {
  static let quickSeconds = 60.0

  private unowned let player: PlayerCore
  /// The scenes of the open file; nil for web links and while nothing is open.
  private(set) var list: ISASceneList?
  /// All scenes are drawn on the seek bar. Never by itself, that would distract from the film: only after it was
  /// switched on in the list, and only for this film.
  var shownOnBar = false { didSet { if shownOnBar != oldValue { bar?.scenesChanged() } } }
  /// The scene that was just saved: its marks stay on the seek bar for a moment, then the bar is clean again.
  private(set) var justSaved: ISAScene?
  private var savedCount = 0
  private static let savedShows = 4.0
  /// Counts openings, so that a late answer for an earlier film is left out.
  private var opening = 0
  private var observer: NSObjectProtocol?

  init(player: PlayerCore) {
    self.player = player
    observer = NotificationCenter.default.addObserver(forName: .isaScenesChanged, object: nil, queue: .main) { [weak self] note in
      guard let self, let list = self.list, note.object as? ISASceneList === list else { return }
      self.changed()
    }
  }

  deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

  private var bar: ISAControlBar? { player.mainWindow.loaded ? player.mainWindow.isaControlBar : nil }

  private func changed() {
    bar?.scenesChanged()
    guard let list, let problem = list.problem else { return }
    ISASceneStore.shared.seen(list)
    switch problem {
    case .cannotSave: say("Scenes could not be saved", "Check that the disk isn't full")
    case .damaged:
      // Not lost in the messages of a film that is opening.
      DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
        self?.say("The saved scenes were damaged", "What could be read is here; a copy of the file was kept")
      }
    }
  }

  // MARK: Opening

  func fileLoaded(duration: Double) {
    close()
    guard let url = player.info.currentURL, url.isFileURL else { return }
    let mine = opening
    ISASceneStore.shared.open(url, duration: duration) { [weak self] list in
      guard let self, self.opening == mine else { return }
      self.list = list
      self.bar?.scenesChanged()
    }
  }

  /// Another film comes, or none: its marks must not land here. (Everything marked is already saved, or waits in the store.)
  func close() {
    opening += 1
    shownOnBar = false
    justSaved = nil
    guard list != nil else { return }
    list = nil
    bar?.scenesChanged()
  }

  // MARK: Marking

  /// Where the film is. While it jumps, where it is going: that is what the bar shows.
  var now: Double {
    let info = player.info
    if let s = info.isaSeek { return s.to }
    if info.isSeeking { return info.videoPosition?.second ?? 0 }
    let t = player.mpv.getDouble(MPVProperty.timePos)
    return t.isFinite && t > 0 ? t : info.videoPosition?.second ?? 0
  }

  static func time(_ t: Double) -> String { VideoTime(t).stringRepresentation }
  static func length(_ s: ISAScene) -> String {
    let n = max(1, Int((s.end - s.start).rounded()))
    return n < 60 ? "\(n) s" : n % 60 == 0 ? "\(n / 60) min" : "\(n / 60) min \(n % 60) s"
  }
  static func range(_ s: ISAScene) -> String { "\(time(s.start)) – \(time(s.end))" }

  private func say(_ title: String, _ detail: String) { player.sendOSD(.customWithDetail(title, detail)) }

  /// The list, or a word on why there is none.
  private func open() -> ISASceneList? {
    if list == nil, player.info.state.active { say("Favorite scenes", "They work with files, not with web links") }
    return list
  }

  func perform(_ a: ISASceneAction) {
    switch a {
    case .start: start(at: now)
    case .end: end(at: now)
    case .quick:
      guard let list = open() else { return }
      if let s = list.mark(last: Self.quickSeconds, before: now) { show(saved: s); say("★ Scene saved", "\(Self.range(s)) · \(Self.length(s))") }
      else { say("Nothing to mark yet", "The film has only just begun") }
    case .next, .previous:
      guard let list = open() else { return }
      let forward = a == .next
      if let s = forward ? list.next(after: now) : list.previous(before: now) { go(to: s) }
      else { say(list.scenes.isEmpty ? "No favorite scenes yet" : forward ? "No later scene" : "No earlier scene",
                 list.scenes.isEmpty ? Self.howTo : "\(list.scenes.count) in this film") }
    case .list:
      guard open() != nil else { return }
      player.mainWindow.showUI()
      bar?.showScenes()
    }
  }

  static var howTo: String {
    guard let a = ISASceneAction.start.shownKey, let b = ISASceneAction.end.shownKey else { return "Click the star where one starts, and again where it ends" }
    return "Click the star, or press \(a), where one starts; again, or \(b), where it ends"
  }

  func start(at t: Double) {
    guard let list = open() else { return }
    let moved = list.openStart != nil
    justSaved = nil
    list.start(at: t)
    say(moved ? "★ Scene start moved" : "★ Scene started", "From \(Self.time(t))" + (ISASceneAction.end.shownKey.map { " · the star or \($0) ends it" } ?? " · the star ends it"))
  }

  func end(at t: Double) {
    guard let list = open() else { return }
    if let s = list.end(at: t) { show(saved: s); say("★ Scene saved", "\(Self.range(s)) · \(Self.length(s))") }
    else if let a = list.openStart { say("That is where the scene starts", "It is still open, from \(Self.time(a))") }
    else { say("No scene was started", Self.howTo) }
  }

  /// The star on the bar: the first click starts a scene, the next one ends and saves it.
  func star() {
    guard let list = open() else { return }
    if list.openStart == nil { start(at: now) } else { end(at: now) }
  }

  private func show(saved s: ISAScene) {
    justSaved = s
    savedCount += 1
    let mine = savedCount
    bar?.scenesChanged()
    DispatchQueue.main.asyncAfter(deadline: .now() + Self.savedShows) { [weak self] in
      guard let self, self.savedCount == mine, self.justSaved != nil else { return }
      self.justSaved = nil
      self.bar?.scenesChanged()
    }
  }

  func go(to s: ISAScene) {
    jump(to: s.start)
    if let list { say("★ \(list.title(of: s))", "\(Self.range(s)) · \(Self.length(s))") }
  }

  func jump(to t: Double) {
    if let bar { bar.jump(to: t, exact: true) } else { player.seek(absoluteSecond: t) }
  }

  // MARK: Tests

  /// `script-message isa-scenes start|end|quick|next|previous|list`, `at start|end <s>`, `mark <from> <to>`, `edit <n>`, `rename <n> <text>`,
  /// `adjust <n> start|end <±s>`, `delete <n>`, `star`, `show [off]`, `undo`, `discard`, `accept`, `decline`, `dump <file>`. n counts from 1.
  func handleMessage(_ args: [String]) {
    let n = args.count > 1 ? Int(args[1]) : nil
    let scene = n.flatMap { n in list.flatMap { $0.scenes.indices.contains(n - 1) ? $0.scenes[n - 1] : nil } }
    switch args.first ?? "" {
    case "at" where args.count > 2: if let t = Double(args[2]) { args[1] == "end" ? end(at: t) : start(at: t) }
    case "mark" where args.count > 2: if let a = Double(args[1]), let b = Double(args[2]) { start(at: a); end(at: b) }
    case "edit": if let scene { player.mainWindow.showUI(); bar?.showScenes(editing: scene.id) }
    case "rename" where args.count > 2: if let scene { list?.rename(scene.id, args.dropFirst(2).joined(separator: " ")) }
    case "adjust" where args.count > 3:
      if let scene, let by = Double(args[3]) { args[2] == "end" ? list?.setEnd(scene.id, scene.end + by) : list?.setStart(scene.id, scene.start + by) }
    case "delete": if let scene { list?.delete(scene.id) }
    case "star": star()
    case "show": shownOnBar = args.count < 2 || args[1] != "off"
    case "undo": list?.undoDelete()
    case "discard": list?.cancelStart()
    case "accept": list?.acceptSuggestion()
    case "decline": list?.declineSuggestion()
    case "dump" where args.count > 1:
      var out = ["file=\(player.info.currentURL?.lastPathComponent ?? "")", "now=\(now)", "ready=\(list?.isReady ?? false)", "open=\(list?.openStart.map { "\($0)" } ?? "")",
                 "shown=\(shownOnBar)", "saved=\(justSaved.map { "\($0.start) \($0.end)" } ?? "")", "suggested=\(list?.suggestion?.scenes.count ?? 0)", "paused=\(player.info.state == .paused)"]
      out += (list?.scenes ?? []).map { "scene=\($0.start) \($0.end) \(list!.title(of: $0))" }
      try? (out.joined(separator: "\n") + "\n").write(toFile: args[1], atomically: true, encoding: .utf8)
    default: ISASceneAction(rawValue: args.first ?? "").map(perform)
    }
  }
}

// MARK: - Playback > Favorite Scenes

final class ISASceneMenu: NSObject, NSMenuDelegate, NSMenuItemValidation {
  static let shared = ISASceneMenu()

  static func install(in playbackMenu: NSMenu, after item: NSMenuItem) {
    let menu = NSMenu(title: "Favorite Scenes")
    menu.delegate = shared
    for (i, a) in ISASceneAction.allCases.enumerated() {
      if a == .next || a == .list { menu.addItem(.separator()) }
      let m = NSMenuItem(title: a.name, action: #selector(choose(_:)), keyEquivalent: "")
      m.tag = i
      m.target = shared
      menu.addItem(m)
    }
    let top = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
    top.image = NSImage(systemSymbolName: "star", accessibilityDescription: nil)
    top.submenu = menu
    playbackMenu.insertItem(top, at: playbackMenu.index(of: item) + 1)
  }

  /// The keys are written behind the names: as menu shortcuts they would also work while typing a name.
  func menuNeedsUpdate(_ menu: NSMenu) {
    for m in menu.items where m.action != nil {
      let a = ISASceneAction.allCases[m.tag]
      m.title = a.name + (a.shownKey.map { "  (\($0))" } ?? "")
    }
  }

  func validateMenuItem(_ item: NSMenuItem) -> Bool {
    let list = PlayerCore.active.isaScenes.list
    switch ISASceneAction.allCases[item.tag] {
    case .end: return list?.openStart != nil
    case .next, .previous: return list?.scenes.isEmpty == false
    default: return list != nil
    }
  }

  @objc private func choose(_ sender: NSMenuItem) { PlayerCore.active.isaScenes.perform(ISASceneAction.allCases[sender.tag]) }
}
