//
//  ISASceneStore.swift
//  ISA Player
//
//  Favorite scenes: the scenes of one video (ISASceneList) and where they are kept (ISASceneStore).
//  One small JSON file per video in ~/Library/Application Support/<bundle id>/favorite_scenes/, named
//  after the video's file name and size, so a moved file or another mount path keeps its scenes.
//  The format is described in the isa-player skill; ISA MontageX may read these files.
//
//  Only Foundation here: isa-build/tools/scenestore builds this file alone and tests it.
//
//  Threads: lists and the store's methods belong to the main thread. Reading a video's size happens on
//  its own queue, because a network drive can block; the JSON files are read and written on `io`.
//

import Foundation

extension Notification.Name {
  /// A list changed; the object is the ISASceneList.
  static let isaScenesChanged = Notification.Name("com.isaplayer.app.scenesChanged")
}

// MARK: - What is saved

struct ISAScene: Codable, Equatable {
  var id = UUID().uuidString
  /// Seconds from the start of the video.
  var start: Double
  var end: Double
  /// Empty until the user names it.
  var title = ""
  var createdAt = ISASceneStore.stamp()
  var updatedAt = ISASceneStore.stamp()
}

struct ISASceneVideo: Codable, Equatable {
  var name: String
  var size: Int64
  var duration = 0.0
  var lastPath = ""

  /// Names from a network drive may spell an accent in two ways: one spelling here.
  init(name: String, size: Int64, duration: Double = 0, lastPath: String = "") {
    self.name = name.precomposedStringWithCanonicalMapping
    self.size = size
    self.duration = duration
    self.lastPath = lastPath
  }

  /// Name of the JSON file. A file name may be 255 bytes long: a very long one is cut and told apart by a hash.
  var key: String {
    var s = name.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
    if s.hasPrefix(".") { s = "_" + s.dropFirst() }
    if s.utf8.count > 180 {
      var hash: UInt64 = 0xcbf29ce484222325   // FNV-1a
      for b in name.utf8 { hash = (hash ^ UInt64(b)) &* 0x100000001b3 }
      while s.utf8.count > 160 { s.removeLast() }
      s += "~" + String(hash, radix: 16)
    }
    return "\(s)-\(size)"
  }
}

struct ISASceneFile: Codable, Equatable {
  static let version = 1
  var version = ISASceneFile.version
  var file: ISASceneVideo
  var scenes: [ISAScene] = []
  /// Start of a scene that has no end yet.
  var openStart: Double?

  enum CodingKeys: String, CodingKey { case version, file, scenes, openStart }

  func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(version, forKey: .version)
    try c.encode(file, forKey: .file)
    try c.encode(scenes, forKey: .scenes)
    try c.encode(openStart, forKey: .openStart)   // null when there is none
  }
}

// MARK: - One video's scenes

final class ISASceneList {
  fileprivate(set) var video: ISASceneVideo
  fileprivate(set) var scenes: [ISAScene] = []
  fileprivate(set) var openStart: Double?
  /// False while the video's size or its saved scenes aren't known yet: marks wait in memory.
  fileprivate(set) var isReady = false
  /// Scenes saved for a file that is probably this one (renamed or replaced). Never taken without asking.
  fileprivate(set) var suggestion: ISASceneFile?
  /// Something the user should know: a damaged file, a failed save.
  fileprivate(set) var problem: Problem?
  enum Problem { case damaged, cannotSave }
  /// The saved file must not be written over (it couldn't be read, nor put aside).
  fileprivate var locked = false
  fileprivate var openStartTouched = false
  /// Deleted since the video was opened, the last one at the end: undo brings them back one by one.
  private(set) var deleted: [ISAScene] = []

  static let shortest = 0.5

  init(video: ISASceneVideo) { self.video = video }

  var contents: ISASceneFile { ISASceneFile(file: video, scenes: scenes, openStart: openStart) }

  /// "Scene 3" until it has a name of its own.
  func title(of scene: ISAScene) -> String {
    if !scene.title.isEmpty { return scene.title }
    return "Scene \((scenes.firstIndex { $0.id == scene.id } ?? scenes.count) + 1)"
  }

  func scene(_ id: String) -> ISAScene? { scenes.first { $0.id == id } }

  /// The scene at `t`, `slack` seconds around it included; the shortest when several overlap.
  func scene(at t: Double, slack: Double = 0) -> ISAScene? {
    scenes.filter { $0.start - slack <= t && t <= $0.end + slack }.min { $0.end - $0.start < $1.end - $1.start }
  }

  func next(after t: Double) -> ISAScene? { scenes.first { $0.start > t + 0.5 } }
  /// A press shortly after a scene's start goes to the one before it.
  func previous(before t: Double) -> ISAScene? { scenes.last { $0.start < t - 3 } }

  // MARK: Changes

  private func inside(_ t: Double) -> Double {
    let t = t.isFinite ? max(0, t) : 0
    return video.duration > 0 ? min(video.duration, t) : t
  }

  private func changed() {
    ISASceneStore.shared.save(self)
    NotificationCenter.default.post(name: .isaScenesChanged, object: self)
  }

  private func add(_ a: Double, _ b: Double) -> ISAScene {
    let s = ISAScene(start: inside(min(a, b)), end: inside(max(a, b)))
    // The same stretch marked twice (a key pressed twice) is one scene.
    if let same = scenes.first(where: { abs($0.start - s.start) < 1 && abs($0.end - s.end) < 1 }) { return same }
    scenes.append(s)
    sort()
    return s
  }

  fileprivate func sort() { scenes.sort { ($0.start, $0.end, $0.id) < ($1.start, $1.end, $1.id) } }

  func start(at t: Double) {
    openStart = inside(t)
    openStartTouched = true
    changed()
  }

  /// Ends the open scene. nil when none is open or it would be too short to be meant (it stays open then).
  func end(at t: Double) -> ISAScene? {
    guard let a = openStart, abs(inside(t) - a) >= Self.shortest else { return nil }
    openStart = nil
    openStartTouched = true
    let s = add(a, t)
    changed()
    return s
  }

  func cancelStart() {
    guard openStart != nil else { return }
    openStart = nil
    openStartTouched = true
    changed()
  }

  /// The last `seconds` before `t`.
  func mark(last seconds: Double, before t: Double) -> ISAScene? {
    let t = inside(t)
    guard t >= Self.shortest else { return nil }
    let s = add(t - seconds, t)
    changed()
    return s
  }

  private func edit(_ id: String, _ change: (inout ISAScene) -> Void) {
    guard let i = scenes.firstIndex(where: { $0.id == id }) else { return }
    let old = scenes[i]
    change(&scenes[i])
    guard scenes[i] != old else { return }
    scenes[i].updatedAt = ISASceneStore.stamp()
    sort()
    changed()
  }

  func rename(_ id: String, _ title: String) {
    let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
    edit(id) { $0.title = String(t.prefix(200)) }
  }

  func setStart(_ id: String, _ t: Double) { edit(id) { $0.start = max(0, min(inside(t), $0.end - Self.shortest)) } }
  func setEnd(_ id: String, _ t: Double) { edit(id) { $0.end = inside(max(t, $0.start + Self.shortest)) } }

  func delete(_ id: String) {
    guard let i = scenes.firstIndex(where: { $0.id == id }) else { return }
    deleted.append(scenes.remove(at: i))
    changed()
  }

  func undoDelete() {
    guard let s = deleted.popLast() else { return }
    scenes.append(s)
    sort()
    changed()
  }

  /// The suggested scenes are this video's: copy them (the other file keeps its own).
  func acceptSuggestion() {
    guard let s = suggestion else { return }
    suggestion = nil
    take(s, keepingOwnStart: openStart != nil)
    changed()
  }

  func declineSuggestion() {
    guard suggestion != nil else { return }
    suggestion = nil
    ISASceneStore.shared.decline(video.key)
    NotificationCenter.default.post(name: .isaScenesChanged, object: self)
  }

  /// Adds scenes that aren't here yet.
  fileprivate func take(_ f: ISASceneFile, keepingOwnStart: Bool) {
    let known = Set(scenes.map(\.id))
    scenes += f.scenes.filter { !known.contains($0.id) }
    if !keepingOwnStart { openStart = f.openStart }
    sort()
  }
}

// MARK: - The files

final class ISASceneStore {
  static let shared = ISASceneStore()

  /// Tests use a folder of their own.
  var folder: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    .appendingPathComponent(Bundle.main.bundleIdentifier ?? "com.isaplayer.app", isDirectory: true)
    .appendingPathComponent("favorite_scenes", isDirectory: true)
  var defaults = UserDefaults.standard
  /// Seconds between two tries to read a video's size; tests shorten it.
  var retryDelay = 3.0
  /// Reads a video's size: nil or 0 when it isn't known (yet).
  var sizeOf: (URL) -> Int64? = { url in
    // Not URL.resourceValues: a URL remembers those.
    ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.int64Value
  }

  private let io = DispatchQueue(label: "com.isaplayer.app.scenes", qos: .userInitiated)
  private let stat = DispatchQueue(label: "com.isaplayer.app.scenes.size", qos: .userInitiated, attributes: .concurrent)

  private final class Weak { weak var list: ISASceneList?; init(_ l: ISASceneList) { list = l } }
  /// The lists in use, by key: two windows with the same video share one.
  private var lists: [String: Weak] = [:]
  /// Lists with marks whose video's size isn't known yet, kept until they are saved.
  private var waiting: [ObjectIdentifier: ISASceneList] = [:]

  static func stamp() -> String { ISO8601DateFormatter().string(from: Date()) }

  // MARK: Opening

  /// The scenes of the video at `url`. `found` gives the list at once (empty, marks are welcome) and again
  /// when the saved scenes are there; that may be another object, shared with another window.
  func open(_ url: URL, duration: Double, found: @escaping (ISASceneList) -> Void) {
    let list = ISASceneList(video: ISASceneVideo(name: url.lastPathComponent, size: 0, duration: duration, lastPath: url.path))
    found(list)
    identify(list, url, delay: retryDelay, found: found)
  }

  private func identify(_ list: ISASceneList, _ url: URL, delay: Double, found: @escaping (ISASceneList) -> Void) {
    let read = sizeOf
    stat.async { [weak list] in
      let size = read(url) ?? 0
      DispatchQueue.main.async { [weak list] in
        guard let list else { return }   // closed, nothing marked
        guard size > 0 else {
          DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak list] in
            if let list { self.identify(list, url, delay: min(60, delay * 1.5), found: found) }
          }
          return
        }
        self.load(list, size: size, found: found)
      }
    }
  }

  private func load(_ list: ISASceneList, size: Int64, found: @escaping (ISASceneList) -> Void) {
    list.video.size = size
    let key = list.video.key, video = list.video
    if let shared = lists[key]?.list, shared !== list {
      // Open in another window: take part in its list.
      let marks = list.contents, touched = list.openStartTouched
      waiting[ObjectIdentifier(list)] = nil
      if !marks.scenes.isEmpty || touched {
        shared.take(marks, keepingOwnStart: !touched)
        if touched { shared.openStartTouched = true }
        save(shared)
      }
      found(shared)
      NotificationCenter.default.post(name: .isaScenesChanged, object: shared)
      return
    }
    lists = lists.filter { $0.value.list != nil }
    lists[key] = Weak(list)
    let skipSuggestion = (defaults.stringArray(forKey: Self.declinedKey) ?? []).contains(key), folder = self.folder
    io.async {
      let r = Self.read(folder, video)
      let match = r.file == nil && !r.exists && !skipSuggestion ? Self.likelyMatch(folder, video) : nil
      DispatchQueue.main.async {
        let marked = !list.scenes.isEmpty || list.openStartTouched
        if let f = r.file {
          list.take(f, keepingOwnStart: list.openStartTouched)
          if list.video.duration <= 0 { list.video.duration = f.file.duration }
        }
        list.locked = r.locked
        if r.damaged { list.problem = r.locked ? .cannotSave : .damaged }
        list.suggestion = match
        list.isReady = true
        self.waiting[ObjectIdentifier(list)] = nil
        // The file remembers where the video was last, for a person or a program reading it.
        if marked || r.salvaged || r.file.map({ $0.file != list.video }) == true { self.save(list) }
        found(list)
        NotificationCenter.default.post(name: .isaScenesChanged, object: list)
      }
    }
  }

  private struct Read { var file: ISASceneFile?; var exists = false, damaged = false, salvaged = false, locked = false }

  static func file(_ folder: URL, _ key: String) -> URL { folder.appendingPathComponent(key + ".json") }

  private static func read(_ folder: URL, _ video: ISASceneVideo) -> Read {
    let url = file(folder, video.key)
    guard FileManager.default.fileExists(atPath: url.path) else { return Read() }
    var r = Read(exists: true)
    let data = try? Data(contentsOf: url)
    if let data, let f = try? JSONDecoder().decode(ISASceneFile.self, from: data), f.version <= ISASceneFile.version, f.scenes.allSatisfy(sound),
       f.openStart.map({ $0.isFinite && $0 >= 0 }) ?? true {
      r.file = f
      return r
    }
    // Damaged, or from a later version: put it aside as it is, then save what can still be read.
    r.damaged = true
    let day = stamp().replacingOccurrences(of: ":", with: "-")
    do {
      // Not ending in .json, so it is never taken for a video's scenes.
      try FileManager.default.moveItem(at: url, to: folder.appendingPathComponent("\(video.key).json.damaged-\(day)-\(UUID().uuidString.prefix(4))"))
    } catch {
      r.locked = true
    }
    if let data, let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
      let scenes = (o["scenes"] as? [Any] ?? []).compactMap { e -> ISAScene? in
        guard let d = try? JSONSerialization.data(withJSONObject: [e]), let s = try? JSONDecoder().decode([ISAScene].self, from: d).first, sound(s) else { return nil }
        return s
      }
      let open = (o["openStart"] as? NSNumber)?.doubleValue
      r.file = ISASceneFile(file: video, scenes: scenes, openStart: open.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil })
      r.salvaged = !scenes.isEmpty
    }
    return r
  }

  private static func sound(_ s: ISAScene) -> Bool { s.start.isFinite && s.end.isFinite && s.start >= 0 && s.end > s.start && !s.id.isEmpty }

  /// Saved scenes that probably belong to this video: the same name (replaced), or the same size and nearly the same length (renamed).
  private static func likelyMatch(_ folder: URL, _ video: ISASceneVideo) -> ISASceneFile? {
    let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    let files = names.filter { $0.hasSuffix(".json") }.compactMap { n -> ISASceneFile? in
      guard let d = try? Data(contentsOf: folder.appendingPathComponent(n)), let f = try? JSONDecoder().decode(ISASceneFile.self, from: d),
            f.version <= ISASceneFile.version, !f.scenes.isEmpty, f.scenes.allSatisfy(sound) else { return nil }
      return f
    }
    func near(_ f: ISASceneFile) -> Bool { f.file.duration > 0 && video.duration > 0 && abs(f.file.duration - video.duration) <= 2 }
    return files.first { $0.file.size == video.size && near($0) }
      ?? files.filter { $0.file.name == video.name }.max { (near($0) ? 1 : 0, $0.scenes.count) < (near($1) ? 1 : 0, $1.scenes.count) }
  }

  private static let declinedKey = "isaScenesDeclined"
  fileprivate func decline(_ key: String) {
    defaults.set(((defaults.stringArray(forKey: Self.declinedKey) ?? []).filter { $0 != key } + [key]).suffix(300).map { $0 }, forKey: Self.declinedKey)
  }

  // MARK: Saving

  /// Writes the list at once, in the background.
  fileprivate func save(_ list: ISASceneList) {
    guard list.isReady else {
      if !list.scenes.isEmpty || list.openStart != nil { waiting[ObjectIdentifier(list)] = list }
      return
    }
    guard list.video.size > 0 else { return }
    guard !list.locked else {
      list.problem = .cannotSave
      return DispatchQueue.main.async { NotificationCenter.default.post(name: .isaScenesChanged, object: list) }
    }
    let contents = list.contents, folder = self.folder
    io.async {
      let ok = Self.write(contents, folder)
      DispatchQueue.main.async {
        if !ok { list.problem = .cannotSave } else if list.problem == .cannotSave { list.problem = nil }
        if !ok { NotificationCenter.default.post(name: .isaScenesChanged, object: list) }
      }
    }
  }

  private static func write(_ f: ISASceneFile, _ folder: URL) -> Bool {
    let e = JSONEncoder()
    e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      try e.encode(f).write(to: file(folder, f.file.key), options: .atomic)
      return true
    } catch {
      return false
    }
  }

  /// Waits until everything asked for so far is on the disk (quitting, tests).
  func flush() { io.sync {} }

  /// The user was told.
  func seen(_ list: ISASceneList) { list.problem = nil }
}
