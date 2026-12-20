//
//  ISAAssistantContext.swift
//  ISA Player
//
//  What the assistant knows about the video when a question is asked: the title worked out from
//  the file name, the position, the dialogue around the playhead (read from the file, subtitles
//  don't have to be on), TMDB's overview and cast, and – for questions about the picture – the
//  exact paused frame, drawn by a separate offscreen engine (so Dolby Vision / HDR colours are
//  right and playback is never touched).
//
//  Also the assistant's settings and its Keychain entries.
//

import Cocoa
import Security

// MARK: - Settings

enum ISAAssistantSettings {
  private static let d = UserDefaults.standard

  static var enabled: Bool {
    get { d.object(forKey: "isaAssistantEnabled") as? Bool ?? true }
    set { d.set(newValue, forKey: "isaAssistantEnabled") }
  }

  /// Read answers aloud when the question was asked by voice.
  private static func int(_ key: String, _ fallback: Int) -> Int {
    d.object(forKey: key) == nil ? fallback : d.integer(forKey: key)
  }

  // Appearance (Isa's settings → Appearance).
  /// Panel background, 0 (see-through) … 4 (solid). Default 2: a step more solid than the first version.
  static var panelOpacity: Int {
    get { min(4, max(0, int("isaAssistantOpacity", 2))) }
    set { d.set(newValue, forKey: "isaAssistantOpacity") }
  }
  /// 0 small, 1 medium, 2 large.
  static var panelSize: Int {
    get { min(2, max(0, int("isaAssistantPanelSize", 1))) }
    set { d.set(newValue, forKey: "isaAssistantPanelSize") }
  }
  static var textSize: Int {
    get { min(2, max(0, int("isaAssistantTextSize", 1))) }
    set { d.set(newValue, forKey: "isaAssistantTextSize") }
  }
  static var orbTheme: Int {
    get { int("isaAssistantOrbTheme", 0) }
    set { d.set(newValue, forKey: "isaAssistantOrbTheme") }
  }
  /// Orb glow: 0 subtle (default), 1 normal, 2 strong.
  static var orbGlow: Int {
    get { min(2, max(0, int("isaAssistantOrbGlow", 0))) }
    set { d.set(newValue, forKey: "isaAssistantOrbGlow") }
  }
  static var panelWidthFactor: CGFloat { [0.84, 1.0, 1.2][panelSize] }
  static var textFactor: CGFloat { [0.9, 1.0, 1.14][textSize] }
  /// Dark tint over the blurred film, per opacity step.
  static var tintAlpha: CGFloat { [0.0, 0.25, 0.45, 0.66, 0.94][panelOpacity] }

  static var speakAnswers: Bool {
    get { d.object(forKey: "isaAssistantSpeak") as? Bool ?? true }
    set { d.set(newValue, forKey: "isaAssistantSpeak") }
  }

  /// Keep every chat in Isa's history on this Mac.
  static var saveHistory: Bool {
    get { d.object(forKey: "isaAssistantSaveHistory") as? Bool ?? true }
    set { d.set(newValue, forKey: "isaAssistantSaveHistory") }
  }

  /// Seconds of quiet after speaking before a dictated question is sent: 2, 3 (default) or 5.
  static let pauseChoices: [Double] = [2, 3, 5]
  static var listenPauseIndex: Int {
    get { min(2, max(0, int("isaAssistantListenPause", 1))) }
    set { d.set(newValue, forKey: "isaAssistantListenPause") }
  }
  static var listenPause: Double {
    let test = d.double(forKey: "isaAssistantListenPauseSeconds")   // tests only (launch argument)
    return test > 0 ? test : pauseChoices[listenPauseIndex]
  }

  /// Isa's speaking voice: engine, voice per engine, speed (0 slower, 1 natural, 2 faster).
  static var voiceEngine: ISAVoiceEngine {
    get { ISAVoiceEngine(rawValue: d.string(forKey: "isaAssistantVoiceEngine") ?? "") ?? .auto }
    set { d.set(newValue.rawValue, forKey: "isaAssistantVoiceEngine") }
  }
  static func voice(for e: ISAVoiceEngine) -> String {
    let v = d.string(forKey: "isaAssistantVoice.\(e.rawValue)") ?? ""
    return v.isEmpty ? e.defaultVoice : v
  }
  static func setVoice(_ v: String, for e: ISAVoiceEngine) { d.set(v, forKey: "isaAssistantVoice.\(e.rawValue)") }
  /// Gemini's voice: 0 Natural (gemini-3.8-flash-tts: the most lifelike, first words ~0.7 s in the app), 1 Quick (gemini-3.8-flash-lite-tts: starts in about half a second, a little flatter).
  static var geminiVoiceQuality: Int {
    get { min(1, max(0, int("isaAssistantGeminiVoiceQuality", 0))) }
    set { d.set(newValue, forKey: "isaAssistantGeminiVoiceQuality") }
  }
  static var voiceSpeed: Int {
    get { min(2, max(0, int("isaAssistantVoiceSpeed", 1))) }
    set { d.set(newValue, forKey: "isaAssistantVoiceSpeed") }
  }

  static var provider: ISAAssistantProviderID {
    get { ISAAssistantProviderID(rawValue: d.string(forKey: "isaAssistantProvider") ?? "") ?? .anthropic }
    set { d.set(newValue.rawValue, forKey: "isaAssistantProvider") }
  }

  /// Chosen model per provider (from the list or typed in).
  static func model(for p: ISAAssistantProviderID) -> String {
    let m = d.string(forKey: "isaAssistantModel.\(p.rawValue)") ?? ""
    return m.isEmpty ? p.defaultModel : m
  }

  static func setModel(_ m: String, for p: ISAAssistantProviderID) {
    d.set(m.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "isaAssistantModel.\(p.rawValue)")
  }

  /// The last model list fetched with the key (ids only, nothing secret).
  static func cachedModels(for p: ISAAssistantProviderID) -> [String] {
    d.stringArray(forKey: "isaAssistantModels.\(p.rawValue)") ?? []
  }

  static func setCachedModels(_ list: [String], for p: ISAAssistantProviderID) {
    d.set(list, forKey: "isaAssistantModels.\(p.rawValue)")
  }

  /// Corrected titles per file (name+size), so a wrong guess is fixed once.
  static func titleOverride(for fileKey: String) -> String? {
    (d.dictionary(forKey: "isaAssistantTitles") as? [String: String])?[fileKey]
  }

  static func setTitleOverride(_ title: String?, for fileKey: String) {
    var all = d.dictionary(forKey: "isaAssistantTitles") as? [String: String] ?? [:]
    all[fileKey] = title?.isEmpty == false ? title : nil
    d.set(all, forKey: "isaAssistantTitles")
  }
}

// MARK: - Keychain

/// API keys live only in the login Keychain, in items named after this app's bundle id (so a test build
/// and the main app never share them). Never in defaults, files or logs.
enum ISAAssistantKeychain {
  enum Account: String { case anthropic, openai, gemini, tmdb, vision, elevenlabs }

  static var service: String { (Bundle.main.bundleIdentifier ?? "com.isaplayer.app") + ".assistant" }

  static func account(for p: ISAAssistantProviderID) -> Account {
    switch p {
    case .anthropic: return .anthropic
    case .openai: return .openai
    case .gemini: return .gemini
    }
  }

  private static func query(_ a: Account, service: String = service) -> [String: Any] {
    [kSecClass as String: kSecClassGenericPassword,
     kSecAttrService as String: service,
     kSecAttrAccount as String: a.rawValue]
  }

  /// Keys saved while Isa was a separate Beta app. The first time one is needed it moves to this
  /// app's own item (macOS may ask once to allow it) and the Beta's item is removed.
  private static var legacyService: String? {
    service == "com.isaplayer.app.assistant" ? "com.isaplayer.beta.assistant" : nil
  }

  private static func hasItem(_ a: Account, service: String) -> Bool {
    var q = query(a, service: service)
    q[kSecReturnAttributes as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    var out: AnyObject?
    return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess
  }

  private static func migrateLegacy(_ a: Account) -> String? {
    guard let old = legacyService, hasItem(a, service: old), let value = read(a, service: old) else { return nil }
    if write(value, for: a) == nil, read(a) == value {
      SecItemDelete(query(a, service: old) as CFDictionary)
    }
    return value
  }

  static func read(_ a: Account, service: String = service) -> String? {
    var q = query(a, service: service)
    q[kSecReturnData as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    var out: AnyObject?
    guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
    let s = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    return s?.isEmpty == false ? s : nil
  }

  /// For tests only: with a provider's base URL pointed elsewhere (`isaAssistantBaseURL.<name>`),
  /// a missing key is replaced by the dummy `isaAssistantTestKey` (default "test-key").
  private static func testKey(_ a: Account) -> String? {
    let d = UserDefaults.standard
    guard !(d.string(forKey: "isaAssistantBaseURL.\(a.rawValue)") ?? "").isEmpty else { return nil }
    return d.string(forKey: "isaAssistantTestKey") ?? "test-key"
  }

  /// The key to use for a request. Reads the Keychain: call off the main thread. With a test server
  /// set up for this account the Keychain is not touched at all.
  static func key(_ a: Account) -> String? { testKey(a) ?? read(a) ?? migrateLegacy(a) }

  /// Whether a request can be made (a key is saved, or a test server is set up).
  static func usable(_ a: Account) -> Bool { has(a) || testKey(a) != nil }

  /// Whether a key is saved, without reading it (an attributes-only query never shows a
  /// Keychain prompt, so this is safe on the main thread).
  static func has(_ a: Account) -> Bool {
    hasItem(a, service: service) || legacyService.map { hasItem(a, service: $0) } == true
  }

  /// Saves (or with an empty string, removes) a key. Returns an error text on failure.
  @discardableResult
  static func write(_ value: String, for a: Account) -> String? {
    let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
    SecItemDelete(query(a) as CFDictionary)
    guard !v.isEmpty else {
      // Removing a key also removes the Beta's old copy, so it can't come back.
      if let old = legacyService { SecItemDelete(query(a, service: old) as CFDictionary) }
      return nil
    }
    var q = query(a)
    q[kSecValueData as String] = Data(v.utf8)
    q[kSecAttrLabel as String] = "ISA Player assistant – \(a.rawValue)"
    let status = SecItemAdd(q as CFDictionary, nil)
    guard status == errSecSuccess else {
      return (SecCopyErrorMessageString(status, nil) as String?) ?? "Keychain error \(status)"
    }
    return nil
  }
}

// MARK: - Title from the file name

struct ISAMediaName: Equatable {
  var title: String
  var year: String?
  var season: Int?
  var episode: Int?
  /// An exact release code such as BKD-322 (kept as written, never "corrected").
  var code: String?

  /// For the panel: "Suits · S4 E4" (a series' year isn't the episode's), "Raja Saab (2026)".
  var panelDisplay: String {
    if let season, let episode { return "\(title) · S\(season) E\(episode)" }
    if let season { return "\(title) · Season \(season)" }
    return title + (year.map { " (\($0))" } ?? "")
  }

  var display: String {
    var s = title
    if let season, let episode { s += String(format: " S%02dE%02d", season, episode) }
    else if let season { s += " Season \(season)" }
    if let year { s += " (\(year))" }
    return s
  }

  /// Release junk that is never part of a title.
  private static let junk = #"(?i)(?<![A-Za-z0-9])(2160p|1080p|720p|576p|480p|4k|8k|uhd|fhd|hd|hdr10\+?|hdr|dv|dovi|dolby[ .]?vision|sdr|x26[45]|h\.?26[45]|hevc|avc|av1|vp9|10bit|8bit|12bit|web-?dl|web-?rip|web|bluray|blu-ray|bdrip|brrip|dvdrip|hdtv|remux|proper|repack|extended|unrated|imax|hybrid|multi|dual|aac[0-9.]*|ac3|eac3|e-ac-3|ddp?[0-9.]*|dd\+[0-9.]*|dts(-?hd)?(-?ma)?|truehd|atmos|[257]\.1|nf|amzn|dsnp|hmax|atvp|zee5|sonyliv|hotstar|jiohotstar|esub|esubs|subs?|hindi|telugu|tamil|malayalam|kannada|english|eng|jpn|org|uncut|uncensored|leaked|first5min|head|sample|cut|clip)(?![A-Za-z0-9])"#

  static func parse(fileName: String, folderName: String? = nil) -> ISAMediaName {
    var name = (fileName as NSString).deletingPathExtension

    // Exact release codes at the start of the name (bkd-322-4k → BKD-322): kept exactly as written.
    if let m = firstMatch(#"^([A-Za-z]{2,6})[-_]?(\d{2,5})(?![0-9])"#, name),
       !(m[2].count == 4 && (m[2].hasPrefix("19") || m[2].hasPrefix("20"))),
       name.range(of: #"(?i)s\d{1,2}e\d{1,3}"#, options: .regularExpression) == nil {
      let code = m[1].uppercased() + "-" + m[2]
      return ISAMediaName(title: code, code: code)
    }

    var season: Int?, episode: Int?
    if let m = firstMatch(#"(?i)(?<![A-Za-z0-9])s(\d{1,2})[ ._-]?e(\d{1,3})"#, name) {
      season = Int(m[1]); episode = Int(m[2])
      name = String(name[..<name.range(of: m[0])!.lowerBound])
    } else if let m = firstMatch(#"(?i)(?<![0-9])(\d{1,2})x(\d{2,3})(?![0-9])"#, name) {
      season = Int(m[1]); episode = Int(m[2])
      name = String(name[..<name.range(of: m[0])!.lowerBound])
    } else if let m = firstMatch(#"(?i)season[ ._-]?(\d{1,2})[ ._-]*episode[ ._-]?(\d{1,3})"#, name) {
      season = Int(m[1]); episode = Int(m[2])
      name = String(name[..<name.range(of: m[0])!.lowerBound])
    }

    // Year: the last plausible year; the title is what comes before it.
    var year: String?
    if let regex = try? NSRegularExpression(pattern: #"(?<![0-9])(19[2-9]\d|20[0-4]\d)(?![0-9])"#) {
      let ns = name as NSString
      let matches = regex.matches(in: name, range: NSRange(location: 0, length: ns.length))
      // A year at the very start is probably part of the title ("2012", "1917").
      if let last = matches.last(where: { $0.range.location > 0 }) {
        year = ns.substring(with: last.range)
        name = ns.substring(to: last.range.location)
      }
    }

    // Everything after the first junk word is release info.
    if let r = name.range(of: junk, options: .regularExpression), r.lowerBound > name.startIndex {
      name = String(name[..<r.lowerBound])
    }
    name = name.replacingOccurrences(of: #"\[[^\]]*\]|\([^)]*\)|\{[^}]*\}"#, with: " ", options: .regularExpression)
    name = name.replacingOccurrences(of: #"[._]+"#, with: " ", options: .regularExpression)
    name = name.replacingOccurrences(of: #"\s+-\s*[A-Za-z0-9]+$"#, with: "", options: .regularExpression)   // "- GROUP"
    name = name.replacingOccurrences(of: #"(?i)\s+season\s*\d+\s*$"#, with: "", options: .regularExpression)
    name = name.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
      .trimmingCharacters(in: CharacterSet(charactersIn: " -–:([{"))

    // Episodes named only by number ("S01E02.mkv") take the series from the folder.
    if name.isEmpty || name.count < 2, let folder = folderName {
      let f = parse(fileName: folder + ".x")
      name = f.title
      if year == nil { year = f.year }
      if season == nil { season = f.season }
    }
    return ISAMediaName(title: name.isEmpty ? (fileName as NSString).deletingPathExtension : name,
                        year: year, season: season, episode: episode)
  }

  /// The episode's own name, when the file has one after its number: "Suits.S04E06.Litt.the.Hell.Up.1080p" → "Litt the Hell Up".
  static func episodeName(in fileName: String) -> String? {
    var name = (fileName as NSString).deletingPathExtension
    guard let r = name.range(of: #"(?i)(?<![A-Za-z0-9])(s\d{1,2}[ ._-]?e\d{1,3}|\d{1,2}x\d{2,3})(?![0-9])"#, options: .regularExpression) else { return nil }
    name = String(name[r.upperBound...])
    if let j = name.range(of: junk, options: .regularExpression) { name = String(name[..<j.lowerBound]) }
    name = name.replacingOccurrences(of: #"\[[^\]]*\]?|\([^)]*\)?|\{[^}]*\}?"#, with: " ", options: .regularExpression)
      .replacingOccurrences(of: #"[._]+|\s+"#, with: " ", options: .regularExpression)
      .replacingOccurrences(of: #"(?<![0-9])(19[2-9]\d|20[0-4]\d)(?![0-9]).*$"#, with: "", options: .regularExpression)
      .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
      .trimmingCharacters(in: CharacterSet(charactersIn: " -–:([{"))
    // A lone number or a time range is not a name ("30to35").
    return name.count > 1 && name.range(of: #"^[0-9 ]*(to)?[0-9 ]*$"#, options: .regularExpression) == nil ? name : nil
  }

  private static func firstMatch(_ pattern: String, _ text: String) -> [String]? {
    guard let regex = try? NSRegularExpression(pattern: pattern),
          let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
    return (0..<m.numberOfRanges).map { i in
      Range(m.range(at: i), in: text).map { String(text[$0]) } ?? ""
    }
  }
}

// MARK: - Snapshot of the player (taken on the main thread when a question is asked)

struct ISAPlayerSnapshot {
  var path: String?
  var url: URL?
  var fileKey: String
  var mediaTitle: String?
  var duration: Double
  var position: Double
  var paused: Bool
  var isLocal: Bool
  /// Subtitle sources to read the dialogue from, best first: (path, ff-index or -1, label).
  var subtitleSources: [(path: String, stream: Int, label: String)]
  /// Black bars (detected or applied) as a crop in source pixels: x, y, w, h, frame w, frame h.
  var crop: (x: Int, y: Int, w: Int, h: Int, fw: Int, fh: Int)?
  /// The audio track playing: ff-index in the file and its language code (for transcribing speech).
  var audio: (stream: Int, lang: String)? = nil
  /// The moment the question was asked (`CACurrentMediaTime`), so a playing film's position can be
  /// worked out later if needed.
  var takenAt: Double = 0

  static func key(for url: URL?) -> String {
    guard let url else { return "none" }
    let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
    return "\(url.lastPathComponent)-\(size)"
  }
}

extension PlayerCore {
  func isaAssistantSnapshot() -> ISAPlayerSnapshot {
    let url = info.currentURL
    let path = url?.isFileURL == true ? url?.path : nil
    let local = url.map { u in
      u.isFileURL && ((try? u.resourceValues(forKeys: [.volumeIsLocalKey]))?.volumeIsLocal ?? true)
    } ?? false

    // Text subtitle tracks: the one on screen, else English, else any; external files are cheap.
    var sources: [(String, Int, String, Int)] = []   // + rank
    let count = mpv.getInt(MPVProperty.trackListCount)
    let textCodecs = ["subrip", "srt", "ass", "ssa", "webvtt", "mov_text", "text", "microdvd", "subviewer"]
    for i in 0..<count {
      guard mpv.getString("track-list/\(i)/type") == "sub" else { continue }
      let codec = mpv.getString("track-list/\(i)/codec") ?? ""
      guard textCodecs.contains(codec) else { continue }
      let lang = (mpv.getString("track-list/\(i)/lang") ?? "").lowercased()
      let title = mpv.getString("track-list/\(i)/title") ?? ""
      let selected = mpv.getFlag("track-list/\(i)/selected")
      let english = lang.hasPrefix("en") || title.lowercased().contains("english")
      let label = [title, lang].filter { !$0.isEmpty }.joined(separator: ", ")
      var rank = selected ? 0 : english ? 2 : 4
      // Forced / signs-only tracks carry a few lines, not the dialogue.
      if mpv.getFlag("track-list/\(i)/forced") || title.lowercased().contains("forced") || title.lowercased().contains("sign") {
        rank += 6
      }
      if mpv.getFlag("track-list/\(i)/external"), let file = mpv.getString("track-list/\(i)/external-filename") {
        let p = file.hasPrefix("file://") ? (URL(string: file)?.path ?? file) : file
        guard FileManager.default.fileExists(atPath: p) else { continue }
        sources.append((p, -1, label.isEmpty ? "external file" : label, rank))
      } else if let path {
        rank += 1   // reading the film itself is slower than a small file
        sources.append((path, mpv.getInt("track-list/\(i)/ff-index"), label.isEmpty ? "embedded" : label, rank))
      }
    }
    sources.sort { $0.3 < $1.3 }

    var crop: (Int, Int, Int, Int, Int, Int)?
    if let path, let cached = info.isaBlackBars.cache[path], let r = cached, r.hasBars {
      crop = (Int(r.x), Int(r.y), Int(r.width), Int(r.height), Int(r.frameWidth), Int(r.frameHeight))
    }
    var audio: (Int, String)?
    for i in 0..<count where mpv.getString("track-list/\(i)/type") == "audio" && mpv.getFlag("track-list/\(i)/selected") {
      if !mpv.getFlag("track-list/\(i)/external") {
        audio = (mpv.getInt("track-list/\(i)/ff-index"), (mpv.getString("track-list/\(i)/lang") ?? "").lowercased())
      }
    }
    // The exact playhead now (the cached position can lag a little while playing).
    let position = mpv.getDouble(MPVProperty.timePos)
    return ISAPlayerSnapshot(
      path: path, url: url, fileKey: ISAPlayerSnapshot.key(for: url),
      mediaTitle: mpv.getString(MPVProperty.mediaTitle),
      duration: info.videoDuration?.second ?? 0,
      position: position > 0 ? position : (info.videoPosition?.second ?? 0),
      paused: info.state == .paused, isLocal: local,
      subtitleSources: sources.map { ($0.0, $0.1, $0.2) }, crop: crop,
      audio: audio, takenAt: CACurrentMediaTime())
  }
}

// MARK: - Dialogue near the playhead

struct ISADialogueLine { var start: Double; var end: Double; var text: String }

enum ISAAssistantDialogue {
  static func time(_ t: Double) -> String { VideoTime(max(0, t)).stringRepresentation }

  /// Subtitle lines in [from, to] from the best text subtitle source of the file.
  /// On a network drive (ISA Mount) only short ranges are read, newest first, each with a short
  /// limit: the part just played is usually in the drive's cache, older parts cost real reading.
  static func lines(_ snap: ISAPlayerSnapshot, from: Double, to: Double) -> (lines: [ISADialogueLine], label: String)? {
    let t0 = CACurrentMediaTime()
    for source in snap.subtitleSources.prefix(2) {
      let external = source.stream < 0
      var found: [ISADialogueLine] = []
      if external || snap.isLocal {
        let timeout = external ? 3.0 : (to - from > 1800 ? 12 : 4)
        found = read(source.path, source.stream, from, to, timeout)
      } else {
        // Newest 30 s first, then older pieces while there is time.
        var hi = to, step = 30.0
        while hi > from, CACurrentMediaTime() - t0 < 5 {
          let lo = max(from, hi - step)
          let part = read(source.path, source.stream, lo, hi, 2.5)
          found = part.filter { $0.start < hi } + found.filter { f in !part.contains { $0.start == f.start } }
          hi = lo
          step = 60
        }
      }
      found = found.filter { $0.end >= from && $0.start <= to }.sorted { $0.start < $1.start }
      if !found.isEmpty { return (found, source.label) }
    }
    return nil
  }

  private static func read(_ path: String, _ stream: Int, _ from: Double, _ to: Double, _ timeout: Double) -> [ISADialogueLine] {
    (ISASubtitleExtractor.lines(inFile: path, streamIndex: Int32(stream), from: from, to: to, timeout: timeout) ?? [])
      .map { ISADialogueLine(start: $0.start, end: $0.end, text: $0.text) }
  }

  /// Lines as text, with a marker at the playhead: lines above it were already heard.
  static func format(_ lines: [ISADialogueLine], playhead: Double?) -> String {
    var out: [String] = []
    var marked = playhead == nil
    for l in lines {
      if !marked, let p = playhead, l.start > p {
        out.append("──── playhead \(time(p)): the viewer is here; lines below are not heard yet ────")
        marked = true
      }
      out.append("[\(time(l.start))] \(l.text)")
    }
    if !marked, let p = playhead { out.append("──── playhead \(time(p)): the viewer is here ────") }
    return out.joined(separator: "\n")
  }

  /// For the question's context: about 2 minutes before to 10 s after the playhead (1 minute
  /// before on a network drive).
  static func gather(_ snap: ISAPlayerSnapshot) -> (text: String, label: String)? {
    let before = snap.isLocal ? 120.0 : 60.0
    guard let found = lines(snap, from: snap.position - before, to: snap.position + 10) else { return nil }
    return (format(Array(found.lines.suffix(80)), playhead: snap.position), found.label)
  }
}

// MARK: - The exact frame

/// One offscreen engine per open file for exact frames (like the seek previews, but with exact
/// seeking and a larger picture). Freed two minutes after the last use. All calls on one serial queue.
final class ISAAssistantFrameGrabber {
  static let width = 1280
  private var renderer: ISAPreviewRenderer?
  private var idleTimer: DispatchWorkItem?
  /// The last frame drawn, so a frame grabbed ahead of the question (on pause) is reused.
  private var last: (path: String, time: Double, result: (Data, CGImage, Double))?

  private var detected: [String: (x: Int, y: Int, w: Int, h: Int, fw: Int, fh: Int)?] = [:]

  /// Draws the frame at `time` and returns it as a JPEG, black bars cut off. Blocks; call off the main thread.
  /// `crop` is the bar crop the player already knows; without one, a local file is checked with the
  /// detector, and any remaining black border is trimmed from the picture itself.
  func jpeg(path: String, time: Double, crop knownCrop: (x: Int, y: Int, w: Int, h: Int, fw: Int, fh: Int)?,
            isLocal: Bool = true) -> (Data, CGImage, Double)? {
    if let last, last.path == path, abs(last.time - time) < 0.02 { scheduleIdle(); return last.result }
    var crop = knownCrop
    if crop == nil, isLocal {
      if let cached = detected[path] { crop = cached } else {
        let r = ISABlackBarDetector.detect(inFile: path, samples: 9)
        let found = r.flatMap { $0.hasBars ? (Int($0.x), Int($0.y), Int($0.width), Int($0.height), Int($0.frameWidth), Int($0.frameHeight)) : nil }
        detected[path] = found
        crop = found
      }
    }
    let r: ISAPreviewRenderer
    if let existing = renderer, existing.path == path { r = existing } else {
      if let old = renderer { old.queue.sync { old.shutdown() } }
      r = ISAPreviewRenderer(path: path, width: ISAAssistantFrameGrabber.width, exact: true)
      renderer = r
    }
    var result: (Data, CGImage, Double)?
    r.queue.sync {
      guard let frame = r.grab(at: time, timeout: 15) else { return }
      var image = frame.image
      if let crop, crop.fw > 0, crop.fh > 0 {
        let kx = Double(image.width) / Double(crop.fw), ky = Double(image.height) / Double(crop.fh)
        let rect = CGRect(x: Double(crop.x) * kx, y: Double(crop.y) * ky,
                          width: Double(crop.w) * kx, height: Double(crop.h) * ky).integral
        if rect.width > 64, rect.height > 64, let cut = image.cropping(to: rect) { image = cut }
      }
      if let rect = ISAAssistantFrameGrabber.contentRect(image), let cut = image.cropping(to: rect) { image = cut }
      let rep = NSBitmapImageRep(cgImage: image)
      if let data = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.85]) { result = (data, image, frame.time) }
    }
    if let result { last = (path, time, result) }
    scheduleIdle()
    return result
  }

  /// The picture without its black border (rows/columns that are almost entirely black), or nil
  /// when there is no border worth cutting. Works on any frame, so network files lose their bars too.
  static func contentRect(_ image: CGImage) -> CGRect? {
    let w = 160, h = max(2, Int(Double(w) * Double(image.height) / Double(max(1, image.width))))
    var pixels = [UInt8](repeating: 0, count: w * h * 4)
    guard let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
    ctx.interpolationQuality = .low
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    func dark(_ x: Int, _ y: Int) -> Bool {
      let i = (y * w + x) * 4
      return max(pixels[i], pixels[i + 1], pixels[i + 2]) < 28
    }
    func rowDark(_ y: Int) -> Bool { (0..<w).filter { dark($0, y) }.count >= w * 97 / 100 }
    func colDark(_ x: Int, _ y0: Int, _ y1: Int) -> Bool {
      let n = y1 - y0 + 1
      return n > 0 && (y0...y1).filter { dark(x, $0) }.count >= n * 97 / 100
    }
    var top = 0, bottom = h - 1
    while top < h / 3, rowDark(top) { top += 1 }
    while bottom > h * 2 / 3, rowDark(bottom) { bottom -= 1 }
    var left = 0, right = w - 1
    while left < w / 3, colDark(left, top, bottom) { left += 1 }
    while right > w * 2 / 3, colDark(right, top, bottom) { right -= 1 }
    // A border of one sample is noise; keep the picture whole.
    guard top > 1 || h - 1 - bottom > 1 || left > 1 || w - 1 - right > 1 else { return nil }
    let kx = Double(image.width) / Double(w), ky = Double(image.height) / Double(h)
    // Bitmap rows start at the top of the picture.
    let rect = CGRect(x: Double(left) * kx, y: Double(top) * ky,
                      width: Double(right - left + 1) * kx, height: Double(bottom - top + 1) * ky).integral
    guard rect.width > 64, rect.height > 64 else { return nil }
    return rect.insetBy(dx: rect.minX > 0 ? 2 : 0, dy: rect.minY > 0 ? 2 : 0)
  }

  private func scheduleIdle() {
    idleTimer?.cancel()
    let item = DispatchWorkItem { [weak self] in self?.close() }
    idleTimer = item
    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 120, execute: item)
  }

  func close() {
    guard let r = renderer else { return }
    renderer = nil
    r.queue.async { r.shutdown() }
  }
}
