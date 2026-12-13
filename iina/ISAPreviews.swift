//
//  ISAPreviews.swift
//  ISA Player
//
//  Seek bar previews: which pictures exist for the playing file, which to fetch next, and where
//  they are saved. One instance per player; all methods are called on the main thread.
//
//  The timeline is cut into slots (10 s for a film). A picture is fetched
//    - at once for the slot under the mouse (the newest request wins), and
//    - in a slow background pass, coarse first (every 5 min, 2.5 min, 1 min, and for local files
//      every slot), that waits whenever playback needs the disk or the network.
//  Pictures are saved as JPEG in ~/Library/Caches/<bundle id>/previews/<file name-size>/, so a
//  film opened again shows every preview at once without reading the film.
//

import Cocoa
import UniformTypeIdentifiers

final class ISAPreviews {

  struct Preview {
    let image: CGImage
    /// Time the picture stands for (its slot).
    let time: Double
    /// False while a nearby picture stands in for the one being fetched.
    let exact: Bool
  }

  // Settings (defaults database, no UI yet).
  static var enabled: Bool { UserDefaults.standard.object(forKey: "isaPreviews") as? Bool ?? true }
  static var backgroundOnNetworkDrives: Bool {
    UserDefaults.standard.object(forKey: "isaPreviewBackgroundOnNetwork") as? Bool ?? true
  }
  /// Saved pictures are trimmed to this many megabytes, least recently opened film first.
  static var diskLimitMB: Int {
    let v = UserDefaults.standard.integer(forKey: "isaPreviewCacheMB")
    return v > 0 ? v : 2048
  }
  static let pictureWidth = 1024

  static var folder: URL {
    FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
      .appendingPathComponent(Bundle.main.bundleIdentifier ?? "com.isaplayer.app", isDirectory: true)
      .appendingPathComponent("previews", isDirectory: true)
  }

  unowned let player: PlayerCore
  /// Called on the main thread when a new picture arrived (the hover view redraws itself).
  var onUpdate: (() -> Void)?

  private final class Session {
    let path: String
    let folder: URL
    let duration: Double
    let step: Double
    let remote: Bool
    let renderer: ISAPreviewRenderer
    /// A second engine only for the spot under the mouse, so pointing never waits behind a
    /// background picture (on a network drive one picture can take a second).
    let hoverRenderer: ISAPreviewRenderer
    var hoverBusy = false
    var available = IndexSet()
    var urgent: Int?
    var background: [Int] = []
    var backgroundCursor = 0
    var busy = false
    var failures = 0
    var failedSlots = Set<Int>()
    var closed = false
    let opened = CACurrentMediaTime()
    var lastSeek = CACurrentMediaTime()
    var lastDrops = -1
    var fetched = 0
    let decoded = NSCache<NSNumber, CGImage>()

    var maxSlot: Int { max(0, Int((duration - 1) / step)) }

    init(path: String, folder: URL, duration: Double, step: Double, remote: Bool) {
      self.path = path; self.folder = folder; self.duration = duration; self.step = step; self.remote = remote
      renderer = ISAPreviewRenderer(path: path, width: ISAPreviews.pictureWidth)
      hoverRenderer = ISAPreviewRenderer(path: path, width: ISAPreviews.pictureWidth)
      decoded.countLimit = 40
    }

    func file(_ slot: Int) -> URL { folder.appendingPathComponent("\(slot).jpg") }
  }

  private var session: Session?
  private var retry: Timer?
  private var idle: Timer?

  init(player: PlayerCore) { self.player = player }

  var isActive: Bool { session != nil }

  // MARK: - File lifecycle

  func fileLoaded() {
    close()
    guard ISAPreviews.enabled, !player.info.isNetworkResource,
          let url = player.info.currentURL, url.isFileURL else { return }
    let duration = player.mpv.getDouble(MPVProperty.duration)
    guard duration > 20, player.mpv.getInt(MPVOption.TrackSelection.vid) != 0,
          !player.mpv.getFlag("current-tracks/video/albumart"),
          !player.mpv.getFlag("current-tracks/video/image") else { return }

    let values = try? url.resourceValues(forKeys: [.volumeIsLocalKey, .fileSizeKey])
    let remote = !(values?.volumeIsLocal ?? true)
    // 10 s slots for anything over ~half an hour; shorter videos get about 200 slots.
    let step = max(1, min(10, (duration / 200).rounded()))
    let name = url.deletingPathExtension().lastPathComponent
      .replacingOccurrences(of: "/", with: "_").prefix(120)
    let folder = ISAPreviews.folder
      .appendingPathComponent("\(name)-\(values?.fileSize ?? 0)", isDirectory: true)
      .appendingPathComponent("s\(Int(step))-w\(ISAPreviews.pictureWidth)", isDirectory: true)
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    // Mark the film as recently used for the size trim.
    try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: folder.deletingLastPathComponent().path)

    let s = Session(path: url.path, folder: folder, duration: duration, step: step, remote: remote)
    for file in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where file.hasSuffix(".jpg") {
      if let slot = Int(file.dropLast(4)), slot >= 0, slot <= s.maxSlot { s.available.insert(slot) }
    }
    // Background order: coarse passes first, each pass skipping what an earlier one covers.
    let levels: [Int]
    if remote {
      levels = ISAPreviews.backgroundOnNetworkDrives ? [30, 15, 6].map { max(1, Int((Double($0) * 10 / step).rounded())) } : []
    } else {
      levels = [30, 6].map { max(1, Int((Double($0) * 10 / step).rounded())) } + [1]
    }
    var seen = s.available
    for level in levels {
      for slot in stride(from: 0, through: s.maxSlot, by: level) where !seen.contains(slot) {
        seen.insert(slot); s.background.append(slot)
      }
    }
    session = s
    isaPreviewLog("open \(url.lastPathComponent) duration=\(Int(duration)) step=\(step) remote=\(remote) saved=\(s.available.count) todo=\(s.background.count)")
    pump()
    ISAPreviews.trimDiskCache(keeping: folder.deletingLastPathComponent())
  }

  func close() {
    retry?.invalidate(); retry = nil
    idle?.invalidate(); idle = nil
    guard let s = session else { return }
    session = nil
    s.closed = true
    for renderer in [s.renderer, s.hoverRenderer] { renderer.queue.async { renderer.shutdown() } }
  }

  /// Playback jumped: give it the connection for a few seconds.
  func playbackSeeked() { session?.lastSeek = CACurrentMediaTime() }

  // MARK: - Pictures

  /// The picture for `seconds`: the exact slot when it is saved, otherwise the nearest saved one
  /// while the exact one is fetched (`onUpdate` fires when it arrives).
  func preview(at seconds: Double) -> Preview? {
    guard let s = session else { return nil }
    let slot = min(s.maxSlot, max(0, Int((seconds / s.step).rounded(.down))))
    if s.available.contains(slot), let image = image(s, slot) {
      return Preview(image: image, time: Double(slot) * s.step, exact: true)
    }
    if s.urgent != slot, !s.failedSlots.contains(slot) {
      s.urgent = slot
      pump()
    }
    let before = s.available.integerLessThanOrEqualTo(slot)
    let after = s.available.integerGreaterThan(slot)
    let nearest: Int?
    switch (before, after) {
    case let (b?, a?): nearest = (slot - b) <= (a - slot) ? b : a
    case let (b?, nil): nearest = b
    case let (nil, a?): nearest = a
    default: nearest = nil
    }
    // A stand-in from far away would show the wrong scene; better none.
    guard let nearest, Double(abs(nearest - slot)) * s.step <= 160, let image = image(s, nearest) else { return nil }
    return Preview(image: image, time: Double(nearest) * s.step, exact: false)
  }

  /// Where a click at `seconds` should land: the moment its preview picture shows, when that
  /// picture is ready. The bytes there were just read for the picture, so on a network drive the
  /// jump starts from data already on the Mac, and the film resumes on exactly the frame shown.
  func landingTime(for seconds: Double) -> Double? {
    guard let s = session else { return nil }
    let slot = min(s.maxSlot, max(0, Int((seconds / s.step).rounded(.down))))
    guard s.available.contains(slot) else { return nil }
    return Double(slot) * s.step
  }

  /// Picture shape (width / height) once known, for laying out the preview before a picture exists.
  var savedCount: Int { session?.available.count ?? 0 }

  private func image(_ s: Session, _ slot: Int) -> CGImage? {
    if let cached = s.decoded.object(forKey: NSNumber(value: slot)) { return cached }
    guard let source = CGImageSourceCreateWithURL(s.file(slot) as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else {
      s.available.remove(slot)
      return nil
    }
    s.decoded.setObject(image, forKey: NSNumber(value: slot))
    return image
  }

  // MARK: - Fetching

  private func pump() {
    guard let s = session, !s.closed else { return }

    // The spot under the mouse: its own engine, right away.
    if let urgent = s.urgent, !s.hoverBusy {
      s.urgent = nil
      if !s.available.contains(urgent), !s.failedSlots.contains(urgent) {
        s.hoverBusy = true
        fetch(urgent, in: s, renderer: s.hoverRenderer, isBackground: false)
      }
    }

    guard !s.busy else { return }
    retry?.invalidate(); retry = nil
    idle?.invalidate(); idle = nil

    while s.backgroundCursor < s.background.count,
          s.available.contains(s.background[s.backgroundCursor]) || s.failedSlots.contains(s.background[s.backgroundCursor]) {
      s.backgroundCursor += 1
    }
    // Several failures in a row (file cut short, drive gone) stop the background pass; a spot
    // the user points at is still tried.
    guard s.backgroundCursor < s.background.count, s.failures < 6 else {
      // Nothing left to fetch: after two quiet minutes free the engines (memory, decoder
      // sessions). They start again by themselves for the next spot pointed at.
      guard !s.hoverBusy else { return }
      let renderers = [s.renderer, s.hoverRenderer]
      idle = Timer.scheduledTimer(withTimeInterval: 120, repeats: false) { _ in
        for renderer in renderers { renderer.queue.async { renderer.shutdown() } }
      }
      return
    }
    guard backgroundAllowed(s) else {
      retry = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { [weak self] _ in self?.pump() }
      return
    }
    s.busy = true
    fetch(s.background[s.backgroundCursor], in: s, renderer: s.renderer, isBackground: true)
  }

  private func fetch(_ slot: Int, in s: Session, renderer: ISAPreviewRenderer, isBackground: Bool) {
    let time = Double(slot) * s.step
    let file = s.file(slot)
    renderer.queue.async { [weak self] in
      guard !s.closed else { return }
      var frame = renderer.grab(at: time, timeout: s.remote ? 15 : 6)
      // A key frame far from the time asked for means the file ends early or is damaged there;
      // saving it would show the wrong scene for this spot.
      if let f = frame, f.time > time + 2 || f.time < time - 90 {
        isaPreviewLog("slot \(slot): asked \(time), got \(f.time) - not saved")
        frame = nil
      }
      var saved = false
      if let frame { saved = ISAPreviews.writeJPEG(frame.image, to: file) }
      DispatchQueue.main.async {
        guard let self, self.session === s else { return }
        if isBackground { s.busy = false } else { s.hoverBusy = false }
        if let frame, saved {
          s.failures = 0
          s.fetched += 1
          s.available.insert(slot)
          s.decoded.setObject(frame.image, forKey: NSNumber(value: slot))
          self.onUpdate?()
        } else {
          if isBackground { s.failures += 1 }
          s.failedSlots.insert(slot)
          isaPreviewLog("slot \(slot) failed (\(s.failures))")
        }
        if !isBackground || s.urgent != nil {
          self.pump()
        } else {
          // Leave gaps between background reads on a network drive, shorter once playback has
          // a long buffer in hand.
          let gap = !s.remote ? 0.02 : (self.player.mpv.getDouble("demuxer-cache-duration") > 90 ? 0.3 : 1.5)
          self.retry = Timer.scheduledTimer(withTimeInterval: gap, repeats: false) { [weak self] _ in self?.pump() }
        }
      }
    }
  }

  /// The background pass must never cost playback anything. On a network drive it runs only while
  /// playback is settled: a few seconds after opening or seeking, not while buffering, and not
  /// while frames are being dropped.
  private func backgroundAllowed(_ s: Session) -> Bool {
    guard player.info.state.active else { return false }
    let now = CACurrentMediaTime()
    guard s.remote else { return now - s.opened > 1 && !player.info.isSeeking }
    guard now - s.opened > 8, now - s.lastSeek > 6, !player.info.isSeeking else { return false }
    if player.mpv.getFlag(MPVProperty.pausedForCache) { s.lastSeek = now; return false }
    // Playback keeps a read-ahead buffer; while it is short (just opened, just seeked, slow
    // connection) every byte should go to it.
    if player.mpv.getDouble("demuxer-cache-duration") < 15, !player.mpv.getFlag("demuxer-cache-idle") {
      return false
    }
    let drops = player.mpv.getInt("frame-drop-count") + player.mpv.getInt("decoder-frame-drop-count")
    defer { s.lastDrops = drops }
    if s.lastDrops >= 0, drops > s.lastDrops {
      // Something is struggling; back off for a while.
      s.lastSeek = now + 10
      return false
    }
    return true
  }

  private static func writeJPEG(_ image: CGImage, to url: URL) -> Bool {
    let tmp = url.appendingPathExtension("tmp")
    guard let dest = CGImageDestinationCreateWithURL(tmp as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return false }
    CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: 0.72] as CFDictionary)
    guard CGImageDestinationFinalize(dest) else { return false }
    _ = try? FileManager.default.removeItem(at: url)
    return (try? FileManager.default.moveItem(at: tmp, to: url)) != nil
  }

  private static func trimDiskCache(keeping current: URL) {
    DispatchQueue.global(qos: .background).async {
      let fm = FileManager.default
      guard let films = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
      var entries: [(url: URL, date: Date, bytes: Int64)] = []
      for film in films {
        var bytes: Int64 = 0
        if let e = fm.enumerator(at: film, includingPropertiesForKeys: [.fileSizeKey]) {
          for case let f as URL in e { bytes += Int64((try? f.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
        }
        let date = (try? film.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
        entries.append((film, date, bytes))
      }
      var total = entries.reduce(0) { $0 + $1.bytes }
      let limit = Int64(diskLimitMB) * 1_048_576
      for entry in entries.sorted(by: { $0.date < $1.date }) where total > limit {
        guard entry.url.standardizedFileURL != current.standardizedFileURL else { continue }
        try? fm.removeItem(at: entry.url)
        total -= entry.bytes
      }
    }
  }

  // MARK: - Testing over mpv's IPC

  /// `script-message isa-preview dump <seconds> <file.jpg>` writes the preview for a time;
  /// `script-message isa-preview stats` logs counts to /tmp/isa-preview.log (with isaPreviewLog on).
  func handleMessage(_ args: [String]) {
    guard let s = session else { isaPreviewLog("no session"); return }
    switch args.first {
    case "dump":
      guard args.count >= 3, let seconds = Double(args[1]) else { return }
      let out = URL(fileURLWithPath: args[2])
      let renderer = s.renderer
      renderer.queue.async {
        if let frame = renderer.grab(at: seconds) { _ = ISAPreviews.writeJPEG(frame.image, to: out) }
      }
    case "stats":
      isaPreviewLog("stats saved=\(s.available.count)/\(s.maxSlot + 1) fetched=\(s.fetched) cursor=\(s.backgroundCursor)/\(s.background.count) failures=\(s.failures)")
    default: break
    }
  }
}
