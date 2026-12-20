//
//  ISABarInfo.swift
//  ISA Player
//
//  What the title layouts of the playback bar say about the film: its name, the line above it
//  ("Season 4 · Episode 6"), the badges (4K, DOLBY VISION, 5.1) and when it ends.
//

import Cocoa

extension ISAMediaName {
  /// The bar's two lines: an episode's own name with the series above it, or the film's name and year.
  static func barTitle(fileName: String, folderName: String?) -> (title: String, line: String) {
    let m = parse(fileName: fileName, folderName: folderName)
    guard let season = m.season else { return (m.title, m.year ?? "") }
    let place = "Season \(season)" + (m.episode.map { " · Episode \($0)" } ?? "")
    if let own = episodeName(in: fileName) { return (own, "\(m.title) · \(place)") }
    return (m.title, place)
  }
}

/// The facts about the current film. Asks the engine only a few times after a film or track change.
final class ISABarInfo {
  private(set) var badges: [String] = []
  private(set) var names: (title: String, line: String) = ("", "")

  private unowned let player: PlayerCore
  private var key = ""
  private var namedURL: String?
  private var reads = 0
  private var nextRead: CFTimeInterval = 0

  init(player: PlayerCore) { self.player = player }

  /// Cheap when nothing changed; called with every refresh of the bar.
  func update() {
    let info = player.info
    let url = info.currentURL
    let network = info.isNetworkResource
    let name = network ? player.getMediaTitle() : url?.lastPathComponent ?? ""
    if namedURL != name {
      namedURL = name
      names = network ? (name, "") : name.isEmpty ? ("", "")
        : ISAMediaName.barTitle(fileName: name, folderName: url?.deletingLastPathComponent().lastPathComponent)
    }
    let now = "\(name)|\(info.vid ?? 0)|\(info.aid ?? 0)|\(info.audioTracks.count)|\(info.state.active)"
    if now != key { key = now; reads = 0; nextRead = 0; badges = [] }
    // The format is only known once the first frames are decoded: look again a few times.
    guard info.state.active, reads < 5, CACurrentMediaTime() >= nextRead else { return }
    reads += 1
    nextRead = CACurrentMediaTime() + Double(reads)
    let mpv = player.mpv!
    let audio = info.audioTracks.first { $0.id == info.aid }
    var list: [String] = []
    // The film's own size, before black bars are cut off: 3840 × 1600 is still 4K.
    let w = max(mpv.getInt("current-tracks/video/demux-w"), mpv.getInt("video-params/w"))
    let h = max(mpv.getInt("current-tracks/video/demux-h"), mpv.getInt("video-params/h"))
    if w >= 7000 || h >= 4000 { list.append("8K") }
    else if w >= 3400 || h >= 2000 { list.append("4K") }
    else if w >= 2400 || h >= 1400 { list.append("1440p") }
    else if w >= 1800 || h >= 1000 { list.append("1080p") }
    else if w >= 1200 || h >= 700 { list.append("720p") }
    let gamma = mpv.getString("video-params/gamma") ?? ""
    if mpv.getInt("current-tracks/video/dolby-vision-profile") > 0 || mpv.getString("video-params/colormatrix") == "dolbyvision" {
      list.append("DOLBY VISION")
    } else if gamma == "pq" { list.append("HDR10") } else if gamma == "hlg" { list.append("HLG") }
    if let channels = [1: "MONO", 2: "STEREO", 6: "5.1", 8: "7.1"][audio?.demuxChannelCount ?? 0] { list.append(channels) }
    if ((audio?.title ?? "") + " " + name).range(of: #"(?i)(?<![a-z])atmos(?![a-z])"#, options: .regularExpression) != nil { list.append("ATMOS") }
    badges = list
  }

  private static let clock: DateFormatter = {
    let f = DateFormatter()
    f.timeStyle = .short
    f.dateStyle = .none
    return f
  }()
  private var endText = "", endMinute = -1

  /// "Ends at 11:42 PM", for `left` seconds of film at `speed`.
  func endsAt(left: Double, speed: Double) -> String {
    guard left > 0, speed > 0 else { return "" }
    let end = Date().addingTimeInterval(left / speed)
    let minute = Int(end.timeIntervalSinceReferenceDate / 60)
    if minute != endMinute { endMinute = minute; endText = "Ends at " + Self.clock.string(from: end) }
    return endText
  }
}
