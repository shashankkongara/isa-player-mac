//
//  ISATrackDefaults.swift
//  ISA Player
//
//  What a file opens with: subtitles off, and the audio track picked by language
//  (Telugu, then Hindi, then English, then whatever the file marks as its default).
//

import Foundation

/// Settings read straight from the defaults database (no Settings UI yet):
///   defaults write <bundle id> isaSubtitlesOffByDefault -bool NO
///   defaults write <bundle id> isaPreferredAudio "telugu,hindi,english"   (empty = leave the file's choice)
enum ISATrackDefaults {
  static var subtitlesOff: Bool {
    UserDefaults.standard.object(forKey: "isaSubtitlesOffByDefault") as? Bool ?? true
  }

  /// Language names in order of preference, lower case.
  static var preferredAudio: [String] {
    let raw = UserDefaults.standard.string(forKey: "isaPreferredAudio") ?? "telugu,hindi,english"
    return raw.lowercased().split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
  }

  /// Language codes (ISO 639-1 / 639-2 / 639-3) for the names a release might use.
  static let codes: [String: [String]] = [
    "telugu": ["te", "tel"],
    "hindi": ["hi", "hin"],
    "english": ["en", "eng"],
    "tamil": ["ta", "tam"],
    "kannada": ["kn", "kan"],
    "malayalam": ["ml", "mal"],
    "japanese": ["ja", "jpn"],
    "bengali": ["bn", "ben"],
    "marathi": ["mr", "mar"],
    "punjabi": ["pa", "pan"],
    "korean": ["ko", "kor"],
    "spanish": ["es", "spa"],
    "french": ["fr", "fre", "fra"],
    "german": ["de", "ger", "deu"],
  ]

  /// Does this track carry the language? Either its language tag is one of the codes
  /// ("tel", "te", "te-IN") or the language name appears anywhere in its title, however long
  /// the title is ("Telugu DD+ 5.1 Atmos 768kbps (Original)").
  static func track(lang: String?, title: String?, isLanguage name: String) -> Bool {
    let tag = (lang ?? "").lowercased()
    let primary = tag.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? tag
    if !primary.isEmpty {
      if primary == name { return true }
      if (codes[name] ?? []).contains(primary) { return true }
    }
    if (title ?? "").lowercased().contains(name) { return true }
    // A tag that is a full name with extras ("telugu (india)").
    if tag.contains(name) { return true }
    return false
  }

  /// The audio track to play, or nil to leave the file's own choice.
  /// `tracks` in file order. Among several tracks of the wanted language the file's default
  /// one wins, else the first.
  static func pick(from tracks: [(id: Int, lang: String?, title: String?, isDefault: Bool)],
                   order: [String] = preferredAudio) -> Int? {
    for name in order {
      let matches = tracks.filter { track(lang: $0.lang, title: $0.title, isLanguage: name) }
      if let best = matches.first(where: { $0.isDefault }) ?? matches.first { return best.id }
    }
    return nil
  }
}

extension PlayerCore {

  /// Runs on the main thread when mpv reports the file as loaded, before playback shows a frame.
  func isaApplyTrackDefaults() {
    if ISATrackDefaults.subtitlesOff {
      // mpv may have picked a subtitle (a default/forced flag in the file, a matching language,
      // an external .srt next to the movie). V turns subtitles on.
      if mpv.getInt(MPVOption.TrackSelection.sid) != 0 {
        _ = mpv.setString(MPVOption.TrackSelection.sid, "no")
      }
      if mpv.getInt(MPVOption.Subtitles.secondarySid) != 0 {
        _ = mpv.setString(MPVOption.Subtitles.secondarySid, "no")
      }
    }

    let order = ISATrackDefaults.preferredAudio
    guard !order.isEmpty else { return }
    let count = mpv.getInt(MPVProperty.trackListCount)
    var tracks: [(id: Int, lang: String?, title: String?, isDefault: Bool)] = []
    for i in 0..<count {
      guard mpv.getString(MPVProperty.trackListNType(i)) == "audio" else { continue }
      tracks.append((id: mpv.getInt(MPVProperty.trackListNId(i)),
                     lang: mpv.getString(MPVProperty.trackListNLang(i)),
                     title: mpv.getString(MPVProperty.trackListNTitle(i)),
                     isDefault: mpv.getFlag(MPVProperty.trackListNDefault(i))))
    }
    guard tracks.count > 1, let want = ISATrackDefaults.pick(from: tracks, order: order) else { return }
    let current = mpv.getInt(MPVOption.TrackSelection.aid)
    if current != want {
      log("ISA Player: audio track \(want) chosen by language order \(order) (was \(current))")
      mpv.setInt(MPVOption.TrackSelection.aid, want)
    }
  }
}
