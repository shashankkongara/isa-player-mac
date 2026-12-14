//
//  ISASubtitleCat.swift
//  ISA Player
//
//  "Get English Subtitles from Subtitlecat": searches subtitlecat.com with the video's file name
//  (e.g. "bkd-322-4k.mp4" → "BKD-322"), keeps only results for that video, and loads the English
//  .srt into the playing video. One match loads at once; several matches show a list to pick from.
//  If a result has no ready-made English file, its original file is translated to English on
//  this Mac with Apple Translation.
//
//  The site has no API: this reads its HTML (search table rows, "-en.srt" download links,
//  "translate_from_server_folder(…)" buttons). If the site is redesigned, update the patterns below.
//

import Cocoa
import NaturalLanguage
import Translation

final class ISASubtitleCat: NSObject {
  struct Result {
    let title: String
    let page: URL
    let from: String        // original language, e.g. "Chinese"
    let downloads: Int
  }

  static let base = URL(string: "https://www.subtitlecat.com/")!
  static let trackName = "English (Subtitlecat)"

  private unowned let player: PlayerCore
  private var task: Task<Void, Never>?

  init(player: PlayerCore) { self.player = player }

  // MARK: - Entry point

  func search() {
    guard let url = player.info.currentURL else { return }
    let query = Self.query(for: url.lastPathComponent)
    guard !query.text.isEmpty else { player.sendOSD(.custom("Can't make a search from this file name")); return }
    isaAutoLog("subtitlecat search \(query.text)")
    player.sendOSD(.custom("Searching Subtitlecat for \(query.text)…"))
    task?.cancel()
    task = Task { @MainActor [weak self] in
      do {
        let results = try await Self.search(query)
        guard let self, !Task.isCancelled else { return }
        isaAutoLog("subtitlecat \(results.count) matches: \(results.map(\.title))")
        switch results.count {
        case 0: self.player.sendOSD(.custom("Subtitlecat has no subtitles for \(query.text)"))
        case 1: await self.load(results[0])
        default: self.choose(from: results, query: query.text)
        }
      } catch is CancellationError {
      } catch {
        self?.fail(error)
      }
    }
  }

  /// For testing over IPC: "script-message isa-subcat search" / "... pick <n>"
  private var lastResults: [Result] = []

  func handleMessage(_ args: [String]) {
    switch args.first {
    case "search": search()
    case "pick":
      if args.dropFirst().first == "all", !lastResults.isEmpty {
        let all = lastResults
        Task { @MainActor in await loadAll(all) }
      } else if let n = Int(args.dropFirst().first ?? ""), lastResults.indices.contains(n) {
        let r = lastResults[n]
        Task { @MainActor in await load(r) }
      }
    default: break
    }
  }

  // MARK: - Search

  /// "bkd-322-4k.mp4" → ("BKD-322", code "BKD-322"). Other names → cleaned-up words, no code.
  static func query(for fileName: String) -> (text: String, code: String?) {
    var name = (fileName as NSString).deletingPathExtension
    let junk = #"(?i)(?<![A-Za-z0-9])(2160p|1080p|720p|480p|4k|8k|uhd|fhd|hdr10\+?|hdr|dv|dovi|sdr|x26[45]|h\.?26[45]|hevc|avc|av1|10bit|web-?dl|webrip|bluray|remux|aac[0-9.]*|ac3|eac3|ddp?[0-9.]*|dts(-hd)?|truehd|atmos)(?![A-Za-z0-9])"#
    name = name.replacingOccurrences(of: junk, with: " ", options: .regularExpression)
    if let r = name.range(of: #"(?<![A-Za-z])[A-Za-z]{2,6}-?\d{2,5}(?!\d)"#, options: .regularExpression) {
      var code = String(name[r]).uppercased()
      if !code.contains("-"), let i = code.firstIndex(where: \.isNumber) { code.insert("-", at: i) }
      return (code, code)
    }
    let words = name.replacingOccurrences(of: #"[._\[\]()\-]+"#, with: " ", options: .regularExpression)
      .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
      .trimmingCharacters(in: .whitespaces)
    return (words, nil)
  }

  static func search(_ query: (text: String, code: String?)) async throws -> [Result] {
    var all = parseResults(try await fetchText(searchURL(query.text)))
    // Since Dec 2026 the site matches whole words only: "BKD-322" no longer finds a subtitle
    // uploaded as "BKD-322un". With nothing found for a code, also ask for the usual upload names.
    if let code = query.code, !all.contains(where: { matches($0.title, query) }) {
      let variants = ["un", "-un", "-C", "C", "-uncensored", "_whisper", "-leak"].map { code + $0 }
      try await withThrowingTaskGroup(of: [Result].self) { group in
        for v in variants { group.addTask { (try? parseResults(await fetchText(searchURL(v)))) ?? [] } }
        for try await r in group { all += r }
      }
    }
    // The site's search is fuzzy (BKD-322 also returns BKD-194…): keep results for this video only,
    // each page once.
    var seen = Set<URL>()
    let matches = all.filter { matches($0.title, query) && seen.insert($0.page).inserted }
    return matches.sorted { $0.downloads > $1.downloads }
  }

  private static func searchURL(_ text: String) -> URL {
    var comps = URLComponents(url: base.appendingPathComponent("index.php"), resolvingAgainstBaseURL: false)!
    comps.queryItems = [URLQueryItem(name: "search", value: text)]
    return comps.url!
  }

  static func parseResults(_ html: String) -> [Result] {
    var results: [Result] = []
    for row in html.components(separatedBy: "<tr>").dropFirst() {
      guard let link = firstMatch(#"<td><a href="(subs/[^"]+\.html)">([^<]*)</a>"#, in: row),
            let page = URL(string: link[1], relativeTo: base) else { continue }
      let from = firstMatch(#"\(translated from ([^)]+)\)"#, in: row)?[1] ?? ""
      let downloads = Int(firstMatch(#"metric-value">(\d+)<span class="sub-table__metric-unit"> downloads"#, in: row)?[1] ?? "") ?? 0
      results.append(Result(title: decodeEntities(link[2]), page: page.absoluteURL, from: from, downloads: downloads))
    }
    return results
  }

  static func matches(_ title: String, _ query: (text: String, code: String?)) -> Bool {
    let t = title.lowercased()
    if let code = query.code {
      // "bkd322" must appear as a whole code: not followed by another digit (BKD-3221).
      let flat = t.filter { $0.isLetter || $0.isNumber }
      let key = code.lowercased().filter { $0.isLetter || $0.isNumber }
      var search = flat.startIndex..<flat.endIndex
      while let r = flat.range(of: key, range: search) {
        let before = r.lowerBound == flat.startIndex ? nil : flat[flat.index(before: r.lowerBound)]
        let after = r.upperBound == flat.endIndex ? nil : flat[r.upperBound]
        if !(after?.isNumber ?? false), !(before?.isLetter ?? false) { return true }
        search = r.upperBound..<flat.endIndex
      }
      return false
    }
    let words = query.text.lowercased().split(separator: " ").map(String.init).filter { $0.count > 1 }
    return !words.isEmpty && words.allSatisfy { t.contains($0) }
  }

  // MARK: - Choosing and loading

  /// Several matches: a sheet on the player window with the results in a drop-down (most
  /// downloaded first). Unlike a pop-up menu it stays open until the user chooses.
  private func choose(from results: [Result], query: String) {
    lastResults = results
    guard let window = player.mainWindow.window else { return }
    let alert = NSAlert()
    alert.messageText = "Subtitlecat: \(results.count) results for \(query)"
    alert.informativeText = "Pick one, or load the English subtitles of all of them as separate tracks (press V to switch between them)."
    alert.addButton(withTitle: "Load English Subtitles")
    alert.addButton(withTitle: "Load All \(results.count)")
    alert.addButton(withTitle: "Cancel")
    let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 460, height: 26), pullsDown: false)
    for r in results {
      var title = r.title
      if !r.from.isEmpty { title += "  ·  from \(r.from)" }
      title += "  ·  \(r.downloads) downloads"
      popup.addItem(withTitle: title)
      popup.lastItem?.title = title   // keep duplicates distinct items
    }
    alert.accessoryView = popup
    alert.beginSheetModal(for: window) { [weak self] response in
      guard let self else { return }
      switch response {
      case .alertFirstButtonReturn:
        let r = results[popup.indexOfSelectedItem]
        self.task?.cancel()
        self.task = Task { @MainActor in await self.load(r) }
      case .alertSecondButtonReturn:
        self.task?.cancel()
        self.task = Task { @MainActor in await self.loadAll(results) }
      default: break
      }
    }
  }

  @MainActor
  private func load(_ result: Result) async {
    do {
      player.sendOSD(.custom("Downloading English subtitles…"))
      let file = try await download(result, announce: true)
      add(file, title: Self.trackName, select: true)
      player.sendOSD(.custom("English subtitles loaded from Subtitlecat · \(result.title)"))
    } catch is CancellationError {
    } catch {
      fail(error)
    }
  }

  /// "Load All": every result's English subtitles as its own track; the first one is selected.
  @MainActor
  private func loadAll(_ results: [Result]) async {
    player.sendOSD(.custom("Downloading \(results.count) English subtitles…"))
    var loaded = 0, skipped = 0
    for r in results {
      do {
        let file = try await download(r, announce: false)
        add(file, title: "English · \(Self.short(r.title))", select: loaded == 0)
        loaded += 1
      } catch is CancellationError {
        return
      } catch {
        skipped += 1
        isaAutoLog("subtitlecat skipped \(r.title): \(error.localizedDescription)")
      }
    }
    var message = loaded == 0 ? "None of the results had English subtitles"
      : "Loaded \(loaded) English subtitle track\(loaded == 1 ? "" : "s") · press V to switch"
    if loaded > 0 && skipped > 0 { message += " · \(skipped) without English skipped" }
    player.sendOSD(.custom(message))
  }

  /// Downloads a result's English .srt (or translates its original) into the cache.
  @MainActor
  private func download(_ result: Result, announce: Bool) async throws -> URL {
    let html = try await Self.fetchText(result.page)
    var text: String
    if let en = Self.firstMatch(#"href="(/subs/[^"]+-en\.srt)""#, in: html)?[1],
       let url = URL(string: en, relativeTo: Self.base) {
      text = try await Self.fetchText(url.absoluteURL)
    } else if let tr = Self.firstMatch(#"translate_from_server_folder\('[^']*',\s*'([^']+)',\s*'([^']+)'\)"#, in: html),
              let url = URL(string: tr[2] + tr[1], relativeTo: Self.base) {
      guard #available(macOS 26.4, *) else { throw Self.error("This result has no English file (translating needs macOS 26.4)") }
      if announce { player.sendOSD(.custom("No English file – translating from \(result.from.isEmpty ? "the original" : result.from)…")) }
      text = try await Self.translateToEnglish(srt: try await Self.fetchText(url.absoluteURL), languageName: result.from)
    } else {
      throw Self.error("No English subtitles on this result")
    }
    text = text.replacingOccurrences(of: "\r\n", with: "\n")
    guard text.contains("-->") else { throw Self.error("The downloaded file isn't a subtitle file") }
    let file = try save(text, title: result.title, page: result.page)
    isaAutoLog("subtitlecat loaded \(result.title): \(text.components(separatedBy: "-->").count - 1) lines → \(file.path)")
    return file
  }

  static func short(_ title: String) -> String {
    title.count > 40 ? String(title.prefix(40)) + "…" : title
  }

  private func save(_ text: String, title: String, page: URL) throws -> URL {
    let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    let dir = caches.appendingPathComponent(Bundle.main.bundleIdentifier ?? "com.isaplayer.app", isDirectory: true)
      .appendingPathComponent("subtitlecat", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let safe = title.replacingOccurrences(of: "[^A-Za-z0-9._-]", with: "_", options: .regularExpression)
    // The site's folder number keeps results with similar (e.g. Japanese) titles apart.
    let folder = page.pathComponents.dropLast().last ?? ""
    let file = dir.appendingPathComponent("\(safe.prefix(80))-\(folder) - \(Self.trackName).srt")
    try text.write(to: file, atomically: true, encoding: .utf8)
    return file
  }

  /// Adds the file as a subtitle track (or reloads it if it's already loaded), optionally selecting it.
  private func add(_ file: URL, title: String, select: Bool) {
    if let id = trackID(for: file.path) {
      player.mpv.command(.subReload, args: [String(id)], checkError: false)
    } else {
      player.mpv.command(.subAdd, args: [file.path, "auto", title, "eng"], checkError: false)
    }
    if select, let id = trackID(for: file.path) { _ = player.mpv.setString("sid", String(id)) }
  }

  private func trackID(for path: String) -> Int? {
    let count = player.mpv.getInt("track-list/count")
    for i in stride(from: count - 1, through: 0, by: -1)
    where player.mpv.getString("track-list/\(i)/external-filename") == path {
      return player.mpv.getInt("track-list/\(i)/id")
    }
    return nil
  }

  private func fail(_ error: Error) {
    isaAutoLog("subtitlecat error: \(error.localizedDescription)")
    player.sendOSD(.custom("Subtitlecat: \(error.localizedDescription)"))
  }

  // MARK: - Translation fallback

  @available(macOS 26.4, *)
  static func translateToEnglish(srt: String, languageName: String) async throws -> String {
    let blocks = srt.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n\n")
      .map { $0.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) }
      .filter { $0.count >= 3 && $0[1].contains("-->") }
    guard !blocks.isEmpty else { throw error("The original file isn't a subtitle file") }
    let texts = blocks.map { $0.dropFirst(2).joined(separator: "\n") }
    let source = language(named: languageName, sample: texts.prefix(50).joined(separator: " "))
    let en = Locale.Language(identifier: "en")
    let status = await LanguageAvailability().status(from: source, to: en)
    guard status == .installed else {
      throw error("Install \(languageName.isEmpty ? "the source language" : languageName) → English in System Settings › General › Language & Region › Translation Languages")
    }
    let session = TranslationSession(installedSource: source, target: en, preferredStrategy: .highFidelity)
    let responses = try await session.translations(from: texts.map { TranslationSession.Request(sourceText: $0) })
    return zip(blocks, responses).enumerated().map { i, pair in
      "\(i + 1)\n\(pair.0[1])\n\(pair.1.targetText)\n"
    }.joined(separator: "\n")
  }

  @available(macOS 26.4, *)
  static func language(named name: String, sample: String) -> Locale.Language {
    switch name.lowercased() {
    case let n where n.contains("chinese"): return Locale.Language(identifier: n.contains("traditional") ? "zh-Hant" : "zh-Hans")
    case "japanese": return Locale.Language(identifier: "ja")
    case "korean": return Locale.Language(identifier: "ko")
    default:
      let recognizer = NLLanguageRecognizer()
      recognizer.processString(sample)
      return Locale.Language(identifier: recognizer.dominantLanguage?.rawValue ?? "ja")
    }
  }

  // MARK: - Helpers

  static func fetchText(_ url: URL) async throws -> String {
    var request = URLRequest(url: url, timeoutInterval: 20)
    request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15",
                     forHTTPHeaderField: "User-Agent")
    let (data, response) = try await URLSession.shared.data(for: request)
    if let http = response as? HTTPURLResponse, http.statusCode != 200 {
      throw error("the site answered \(http.statusCode)")
    }
    return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
  }

  static func firstMatch(_ pattern: String, in text: String) -> [String]? {
    guard let re = try? NSRegularExpression(pattern: pattern),
          let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
    return (0..<m.numberOfRanges).map { i in
      Range(m.range(at: i), in: text).map { String(text[$0]) } ?? ""
    }
  }

  static func decodeEntities(_ s: String) -> String {
    s.replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&quot;", with: "\"")
      .replacingOccurrences(of: "&#039;", with: "'").replacingOccurrences(of: "&#39;", with: "'")
      .replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
      .trimmingCharacters(in: .whitespaces)
  }

  static func error(_ message: String) -> NSError {
    NSError(domain: "ISASubtitleCat", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
  }
}
