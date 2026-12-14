//
//  ISAAssistant.swift
//  ISA Player
//
//  The in-player AI assistant (Beta): one per player window. Keeps the chat per file for the
//  session (memory only), gathers the context when a question is asked, sends it to the chosen
//  provider and streams the answer into the panel (ISAAssistantPanel).
//
//  Nothing is sent anywhere until a question is asked (the TMDB lookup may run when the panel is
//  first opened, if a TMDB key is set). All network and file work runs off the main thread.
//

import Cocoa

final class ISAAssistantMessage {
  enum Role { case user, assistant, notice }
  let role: Role
  var text: String
  var status: String?
  var error: String?
  var sources: [ISAAssistantSource] = []
  var suggestions: [String] = []
  var thumbnail: NSImage?
  var frameTime: Double?
  var note: String?
  var lookup: ISAVisionLookup?
  var streaming = false
  /// The model's friendly name, shown quietly under the answer.
  var provider: String?
  /// "Search deeper" answer.
  var deep = false
  /// Asked by voice (the answer is read out).
  var spoken = false
  /// The Sources row under this answer is open.
  var sourcesOpen = false

  init(role: Role, text: String) {
    self.role = role
    self.text = text
  }
}

final class ISAAssistant {
  unowned let player: PlayerCore
  /// Chats per file (name + size) for this run of the app.
  private static var histories: [String: [ISAAssistantMessage]] = [:]
  private static var tmdbMemory: [String: ISATMDBInfo] = [:]

  private(set) var messages: [ISAAssistantMessage] = []
  private(set) var fileKey = "none"
  private(set) var tmdb: ISATMDBInfo?
  private var task: Task<Void, Never>?
  private var tmdbTask: Task<Void, Never>?
  private let grabber = ISAAssistantFrameGrabber()
  private let workQueue = DispatchQueue(label: "com.isaplayer.assistant", qos: .userInitiated)

  /// Called on the main thread whenever the chat or its state changes.
  var onChange: (() -> Void)?

  var isBusy: Bool { task != nil }

  init(player: PlayerCore) {
    self.player = player
  }

  // MARK: File

  /// The title used for questions: the user's correction, else parsed from the file name.
  var name: ISAMediaName {
    let snapURL = player.info.currentURL
    if let t = ISAAssistantSettings.titleOverride(for: fileKey) {
      var n = ISAMediaName.parse(fileName: t + ".x")
      n.title = n.title.isEmpty ? t : n.title
      return n
    }
    let file = snapURL?.lastPathComponent ?? (player.mpv.getString(MPVProperty.mediaTitle) ?? "")
    let folder = snapURL?.deletingLastPathComponent().lastPathComponent
    let parsed = ISAMediaName.parse(fileName: file, folderName: folder)
    // A cut or renamed file ("RajaSaab-DV-head.mkv") may still carry the full title in its metadata.
    if parsed.year == nil, parsed.season == nil, parsed.code == nil,
       let meta = player.mpv.getString(MPVProperty.mediaTitle), meta != file {
      let m = ISAMediaName.parse(fileName: meta + ".x")
      if m.year != nil || m.season != nil { return m }
    }
    return parsed
  }

  /// The panel was opened or the file changed: load this file's chat.
  func refreshFile() {
    let key = ISAPlayerSnapshot.key(for: player.info.currentURL)
    guard key != fileKey else { return }
    if fileKey != "none" { ISAAssistant.histories[fileKey] = messages }
    cancel()
    fileKey = key
    previousMessages = []
    messages = ISAAssistant.histories[key] ?? []
    tmdb = ISAAssistant.tmdbMemory[key] ?? loadTMDBCache(key)
    grabber.close()
    onChange?()
  }

  func clear() {
    cancel()
    messages = []
    previousMessages = []
    ISAAssistant.histories[fileKey] = []
    onChange?()
  }

  /// The chat set aside by "New chat", one step back (per window, until the file changes).
  private(set) var previousMessages: [ISAAssistantMessage] = []

  /// Starts a fresh chat and keeps the current one one click away.
  func newChat() {
    cancel()
    if !messages.isEmpty { previousMessages = messages }
    messages = []
    ISAAssistant.histories[fileKey] = []
    onChange?()
  }

  /// Brings back the chat set aside by `newChat()`.
  func restorePrevious() {
    guard !previousMessages.isEmpty, !isBusy else { return }
    messages = previousMessages
    previousMessages = []
    ISAAssistant.histories[fileKey] = messages
    onChange?()
  }

  func setTitle(_ title: String) {
    ISAAssistantSettings.setTitleOverride(title, for: fileKey)
    tmdb = nil
    ISAAssistant.tmdbMemory[fileKey] = nil
    try? FileManager.default.removeItem(at: tmdbCacheURL(fileKey))
    onChange?()
    lookUpTMDBIfNeeded()
  }

  func fileClosed() {
    if fileKey != "none" { ISAAssistant.histories[fileKey] = messages }
    cancel()
    grabber.close()
  }

  // MARK: TMDB

  private func tmdbCacheURL(_ key: String) -> URL {
    let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
      .appendingPathComponent(Bundle.main.bundleIdentifier ?? "com.isaplayer.app", isDirectory: true)
      .appendingPathComponent("assistant/tmdb", isDirectory: true)
    let safe = key.replacingOccurrences(of: "/", with: "_")
    return caches.appendingPathComponent(safe + ".json")
  }

  private func loadTMDBCache(_ key: String) -> ISATMDBInfo? {
    guard let data = try? Data(contentsOf: tmdbCacheURL(key)) else { return nil }
    return try? JSONDecoder().decode(ISATMDBInfo.self, from: data)
  }

  /// Looks the title up on TMDB once per file (cached on disk), when a TMDB key is saved.
  func lookUpTMDBIfNeeded() {
    guard ISAAssistantSettings.enabled, tmdb == nil, tmdbTask == nil, fileKey != "none",
          ISAAssistantKeychain.usable(.tmdb), name.code == nil else { return }
    let name = self.name, key = fileKey, duration = player.info.videoDuration?.second ?? 0
    let cacheURL = tmdbCacheURL(key)
    tmdbTask = Task.detached { [weak self] in
      var found: ISATMDBInfo?
      if let k = ISAAssistantKeychain.key(.tmdb) { found = try? await ISATMDB.lookup(name, duration: duration, key: k) }
      if let found, let data = try? JSONEncoder().encode(found) {
        try? FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: cacheURL)
      }
      await MainActor.run {
        guard let self else { return }
        self.tmdbTask = nil
        if let found { ISAAssistant.tmdbMemory[key] = found }
        if self.fileKey == key, let found { self.tmdb = found; self.onChange?() }
      }
    }
  }

  // MARK: Asking

  /// The assistant's name, everywhere it is shown or told to the model.
  static let displayName = "Isa"

  static let chips = ["Who is in this frame?", "What is happening here?", "What did they just say?"]

  /// Whether a question is about the picture (then the frame is sent).
  static func wantsFrame(_ q: String) -> Bool {
    let s = q.lowercased()
    let words = ["this frame", "this scene", "this shot", "on screen", "on-screen", "in the picture", "in this picture",
                 "who is this", "who's this", "who is in", "who are", "who is that", "who's that", "wearing",
                 "what is happening", "what's happening", "happening here", "look at", "can you see", "background",
                 "this place", "where is this", "this car", "this song", "what is this", "what's this", "identify"]
    // "What is this movie about?" is about the whole title, not the picture.
    let whole = ["this movie", "this film", "this show", "this series", "this episode", "this season"]
    if whole.contains(where: { s.contains($0) }) && !["frame", "scene", "shot", "screen", "picture", "who"].contains(where: { s.contains($0) }) {
      return false
    }
    return words.contains { s.contains($0) }
  }

  /// Whether to run the reverse image lookup (questions about people on screen).
  static func wantsPeople(_ q: String) -> Bool {
    let s = q.lowercased()
    return ["who", "actor", "actress", "character", "identify", "name of", "cast"].contains { s.contains($0) }
  }

  func cancel() {
    task?.cancel()
    task = nil
    for m in messages where m.streaming {
      m.streaming = false
      m.status = nil
      if m.text.isEmpty && m.error == nil { m.error = "Stopped." }
    }
    speaker?.stop()
  }

  func stop() {
    cancel()
    onChange?()
  }

  /// Speaks answers to questions asked by voice (set by the panel).
  var speaker: ISAAssistantSpeaker?

  /// Draws the paused frame ahead of a question, so "who is this" doesn't wait for it. Local work
  /// only (nothing is sent); skipped while playing.
  func prepareFrame() {
    guard ISAAssistantSettings.enabled, player.info.state == .paused, player.info.vid != 0 else { return }
    let snap = player.isaAssistantSnapshot()
    guard let path = snap.path else { return }
    let grabber = self.grabber
    workQueue.async { _ = grabber.jpeg(path: path, time: snap.position, crop: snap.crop, isLocal: snap.isLocal) }
  }

  /// Ask again with more thinking and more searching.
  func askDeeper(_ reply: ISAAssistantMessage) {
    guard let i = messages.firstIndex(where: { $0 === reply }), i > 0, messages[i - 1].role == .user else { return }
    let q = messages[i - 1]
    ask(q.text, attachFrame: q.thumbnail != nil, deep: true)
  }

  /// Ask a question. `attachFrame` forces the frame on; otherwise the question decides.
  /// `spoken`: asked by voice, so the answer is read out too. `deep`: slower, more thorough.
  func ask(_ question: String, attachFrame: Bool, spoken: Bool = false, deep: Bool = false) {
    let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !q.isEmpty else { return }
    refreshFile()
    cancel()
    let providerID = ISAAssistantSettings.provider
    let model = ISAAssistantSettings.model(for: providerID)
    let user = ISAAssistantMessage(role: .user, text: q)
    user.deep = deep
    let reply = ISAAssistantMessage(role: .assistant, text: "")
    reply.provider = ISAAssistantProviderID.prettyModel(model)
    reply.deep = deep
    reply.spoken = spoken
    messages.append(user)
    messages.append(reply)

    guard ISAAssistantSettings.enabled else {
      reply.error = "\(ISAAssistant.displayName) is switched off. Turn it on in settings (gear icon)."
      onChange?()
      return
    }
    guard ISAAssistantKeychain.usable(ISAAssistantKeychain.account(for: providerID)) else {
      reply.error = "No \(providerID.displayName) API key yet. Click the gear icon, paste your key and press Save."
      onChange?()
      return
    }

    let snap = player.isaAssistantSnapshot()
    let name = self.name
    let tmdbKnown = tmdb
    let sendFrame = (attachFrame || ISAAssistant.wantsFrame(q)) && snap.path != nil && player.info.vid != 0
    let people = sendFrame && ISAAssistant.wantsPeople(q)
    // History: earlier questions and answers as plain text (no frames, no old context).
    let history: [ISAAssistantTurn] = messages.dropLast(2).compactMap { m in
      switch m.role {
      case .user: return ISAAssistantTurn(role: .user, text: m.text)
      case .assistant: return m.text.isEmpty ? nil : ISAAssistantTurn(role: .assistant, text: m.text)
      case .notice: return nil
      }
    }
    reply.streaming = true
    reply.status = sendFrame ? "Looking at the frame…" : "Reading the dialogue…"
    onChange?()

    let grabber = self.grabber
    let queue = workQueue
    let key = fileKey
    let speaker = spoken && ISAAssistantSettings.speakAnswers ? self.speaker : nil
    let t0 = CACurrentMediaTime()
    task = Task.detached(priority: .userInitiated) { [weak self] in
      func ui(_ change: @escaping () -> Void) async {
        await MainActor.run { change(); self?.onChange?() }
      }
      // Keys are read here, off the main thread (a Keychain prompt would block).
      guard let apiKey = ISAAssistantKeychain.key(ISAAssistantKeychain.account(for: providerID)) else {
        await ui { reply.streaming = false; reply.status = nil; reply.error = "Couldn't read the API key from the Keychain." }
        await MainActor.run { if self?.task != nil { self?.task = nil } }
        return
      }

      // Frame, dialogue and title details at the same time.
      async let grabbed: (Data, CGImage, Double)? = {
        guard sendFrame, let path = snap.path else { return nil }
        return await withCheckedContinuation { c in
          queue.async { c.resume(returning: grabber.jpeg(path: path, time: snap.position, crop: snap.crop, isLocal: snap.isLocal)) }
        }
      }()
      async let dialogueRead: (text: String, label: String)? = withCheckedContinuation { c in
        DispatchQueue.global(qos: .userInitiated).async { c.resume(returning: ISAAssistantDialogue.gather(snap)) }
      }
      async let tmdbRead: ISATMDBInfo? = {
        if let tmdbKnown { return tmdbKnown }
        guard name.code == nil, let tmdbKey = ISAAssistantKeychain.key(.tmdb) else { return nil }
        return try? await ISATMDB.lookup(name, duration: snap.duration, key: tmdbKey)
      }()

      var jpeg: Data?
      if let (data, image, _) = await grabbed {
        jpeg = data
        let thumb = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
        await ui { user.thumbnail = thumb; user.frameTime = snap.position }
      } else if sendFrame {
        await ui { user.note = "Couldn't grab the frame; asking without it." }
      }
      let tFrame = CACurrentMediaTime()

      // Reverse image lookup for people (needs the frame), while the rest finishes.
      var lookup: ISAVisionLookup?
      var lookupError: String?
      if people, let jpeg, let visionKey = ISAAssistantKeychain.key(.vision) {
        await ui { reply.status = "Searching for the picture…" }
        do { lookup = try await ISAVisionLookup.run(jpeg: jpeg, key: visionKey) } catch { lookupError = error.localizedDescription }
        if let lookup { await ui { reply.lookup = lookup } }
      }
      let dialogue = await dialogueRead
      let info = await tmdbRead
      if let info, tmdbKnown == nil {
        await MainActor.run {
          ISAAssistant.tmdbMemory[key] = info
          if self?.fileKey == key { self?.tmdb = info }
        }
      }
      if Task.isCancelled { return }
      let tPrep = CACurrentMediaTime()

      let context = ISAAssistant.contextText(snap: snap, name: name, tmdb: info, dialogue: dialogue,
                                             frameSent: jpeg != nil, lookup: lookup, lookupError: lookupError,
                                             peopleQuestion: people)
      var asked = context + "\n\n[Question]\n" + q
      if deep { asked += "\n\n(The viewer asked for a thorough answer: search as much as you need and give more detail.)" }
      let turns = history + [ISAAssistantTurn(role: .user, text: asked, jpeg: jpeg)]
      var request = ISAAssistantRequest(model: model, system: ISAAssistant.systemPrompt, turns: turns)
      request.fast = !deep
      await ui { reply.status = people ? "Checking the cast…" : "Thinking…" }

      var buffer = ""
      var lastFlush = CACurrentMediaTime()
      var tFirst: Double?
      do {
        for try await event in providerID.makeClient().stream(request, key: apiKey) {
          if Task.isCancelled { break }
          switch event {
          case .text(let t):
            if tFirst == nil { tFirst = CACurrentMediaTime() }
            buffer += t
            speaker?.feed(t)
            if CACurrentMediaTime() - lastFlush > 0.05 {
              let chunk = buffer; buffer = ""; lastFlush = CACurrentMediaTime()
              await ui { reply.text += chunk; reply.status = nil }
            }
          case .status(let s):
            let chunk = buffer; buffer = ""
            await ui { reply.text += chunk; if reply.text.isEmpty { reply.status = s } }
          case .source(let s):
            await ui { if !reply.sources.contains(s) { reply.sources.append(s) } }
          case .searchSuggestions(let list):
            await ui { reply.suggestions = list }
          case .refusal(let why):
            await ui { reply.note = "The model declined" + (why.map { ": \($0)" } ?? ".") }
          case .truncated(let why):
            await ui { reply.note = why }
          }
        }
        let rest = buffer
        await ui { reply.text += rest; reply.streaming = false; reply.status = nil }
        if !Task.isCancelled { speaker?.finish() }
      } catch {
        let rest = buffer
        let message = Task.isCancelled ? nil : error.localizedDescription
        await ui { reply.text += rest; reply.streaming = false; reply.status = nil; if let message { reply.error = message } }
        speaker?.stop()
      }
      let tEnd = CACurrentMediaTime()
      // Timings only (no text, no keys) for speed checks.
      let line = String(format: "%@ %@ %@ frame=%.0fms prep=%.0fms first=%@ total=%.0fms answer=%d chars sources=%d\n",
                        ISO8601DateFormatter().string(from: Date()), providerID.rawValue, model,
                        (tFrame - t0) * 1000, (tPrep - t0) * 1000,
                        tFirst.map { String(format: "%.0fms", ($0 - t0) * 1000) } ?? "-",
                        (tEnd - t0) * 1000, reply.text.count, reply.sources.count)
      ISAAssistant.logTiming(line)
      await MainActor.run {
        // Show what the lookup found when the model didn't name anyone.
        if people, lookup?.isEmpty == false, reply.note != nil || reply.error != nil || reply.text.count < 20 {
          reply.note = (reply.note.map { $0 + " " } ?? "") + "Here is what the image search found:"
        }
        self?.task = nil
        self?.onChange?()
      }
    }
  }

  static func timestamp() -> String {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f.string(from: Date())
  }

  static func logTiming(_ line: String) {
    let url = URL(fileURLWithPath: "/tmp/isa-assistant-timings.log")
    guard let data = line.data(using: .utf8) else { return }
    if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(data); try? h.close() }
    else { try? data.write(to: url) }
  }

  // MARK: Prompt

  static let systemPrompt = """
  You are \(displayName), the assistant inside ISA Player, a Mac video player. The viewer asks about \
  the film or episode they are watching. Each question comes with player context: the title from the \
  file name, the position, nearby subtitle dialogue, and sometimes the cast list, the exact frame on \
  screen and reverse image search results.

  Style:
  - Answer directly. No preamble ("Sure", "Great question", "The people visible in this frame are:") \
  and no closing summary.
  - Short by default: one to three sentences, or a tight list. More detail only when asked.
  - Light Markdown only (bold, short lists). Always English, even when the film or its subtitles are \
  in another language; translate quotes.
  - No spoilers beyond the current position unless asked. A recap covers only what happened so far.
  - If the title from the file name looks wrong, say in a few words what you assumed.

  "Who is in this frame" questions:
  - Name only people whose face is clearly visible in the frame. One line each: **Actor** as Character.
  - Skip anyone whose face is hidden, blurred, cropped, turned away or too small to recognise. Do not \
  mention them and do not guess who they might be from the story.
  - No confidence labels. If you are unsure about a face, add "(probably)" after the name; if you \
  cannot tell at all, leave that person out.
  - If nobody is clearly visible, say so in one sentence.
  - Use the cast list, the dialogue and the image search results as evidence. Search the web when you \
  need the cast or the character names.
  - These are performers in a released film or series, identified in their screen roles.
  """

  static func contextText(snap: ISAPlayerSnapshot, name: ISAMediaName, tmdb: ISATMDBInfo?,
                          dialogue: (text: String, label: String)?, frameSent: Bool,
                          lookup: ISAVisionLookup?, lookupError: String?, peopleQuestion: Bool) -> String {
    var lines = ["[Player context]"]
    if let url = snap.url {
      lines.append("File name: \(url.lastPathComponent)")
      lines.append("Folder: \(url.deletingLastPathComponent().lastPathComponent)")
    }
    lines.append("Title from the file name: \(name.display)" + (name.code.map { " (exact release code \($0); search for this exact code only)" } ?? ""))
    if let t = snap.mediaTitle, !t.isEmpty, t != snap.url?.lastPathComponent { lines.append("Title in the file's metadata: \(t)") }
    let pos = VideoTime(snap.position).stringRepresentation, dur = VideoTime(snap.duration).stringRepresentation
    lines.append("Position: \(pos) of \(dur) (\(snap.paused ? "paused" : "playing"))")
    if let tmdb { lines.append(tmdb.summary) }
    if let dialogue {
      lines.append("Dialogue from the subtitles (\(dialogue.label)), up to 10 s after the position:")
      lines.append(dialogue.text)
    } else {
      lines.append("Dialogue: no text subtitle track available.")
    }
    if frameSent { lines.append("The attached picture is the exact frame on screen at \(pos), black bars removed.") }
    if peopleQuestion {
      if let lookup { lines.append("Reverse image lookup results for this frame (Google Cloud Vision web detection):\n" + lookup.summary) }
      else if let lookupError { lines.append("Reverse image lookup failed: \(lookupError)") }
      else if frameSent { lines.append("Reverse image lookup: not set up (no Google Cloud Vision key).") }
    }
    return lines.joined(separator: "\n")
  }

  // MARK: Test hooks (`script-message isa-assistant …`)

  func dump(to path: String, panelOpen: Bool) {
    let list: [[String: Any]] = messages.map { m in
      var d: [String: Any] = ["role": "\(m.role)", "text": m.text, "streaming": m.streaming]
      if let s = m.status { d["status"] = s }
      if let e = m.error { d["error"] = e }
      if let n = m.note { d["note"] = n }
      if !m.sources.isEmpty { d["sources"] = m.sources.map { ["url": $0.url, "title": $0.title ?? ""] } }
      if !m.suggestions.isEmpty { d["suggestions"] = m.suggestions }
      if let t = m.thumbnail { d["thumbnail"] = "\(Int(t.size.width))x\(Int(t.size.height))" }
      if let t = m.frameTime { d["frameTime"] = t }
      if let l = m.lookup { d["lookup"] = l.summary }
      if let p = m.provider { d["provider"] = p }
      return d
    }
    let p = ISAAssistantSettings.provider
    let state: [String: Any] = [
      "panelOpen": panelOpen, "busy": isBusy, "fileKey": fileKey, "title": name.display,
      "tmdb": tmdb?.summary ?? NSNull(), "provider": p.rawValue, "model": ISAAssistantSettings.model(for: p),
      "enabled": ISAAssistantSettings.enabled,
      "keysSaved": ["anthropic": ISAAssistantKeychain.has(.anthropic), "openai": ISAAssistantKeychain.has(.openai),
                    "gemini": ISAAssistantKeychain.has(.gemini), "tmdb": ISAAssistantKeychain.has(.tmdb),
                    "vision": ISAAssistantKeychain.has(.vision)],
      "messages": list,
    ]
    if let data = try? JSONSerialization.data(withJSONObject: state, options: [.prettyPrinted, .sortedKeys]) {
      try? data.write(to: URL(fileURLWithPath: path))
    }
  }

  /// Saves the exact frame at the current position as a JPEG (frame grab check).
  func saveFrame(to path: String) {
    let snap = player.isaAssistantSnapshot()
    guard let file = snap.path else { return }
    let grabber = self.grabber
    workQueue.async {
      let t0 = CACurrentMediaTime()
      let result = grabber.jpeg(path: file, time: snap.position, crop: snap.crop, isLocal: snap.isLocal)
      try? result?.0.write(to: URL(fileURLWithPath: path))
      let info = String(format: "requested %.3f, drawn %.3f, in %.0f ms, %@\n", snap.position, result?.2 ?? -1,
                        (CACurrentMediaTime() - t0) * 1000, result.map { "\($0.1.width)x\($0.1.height)" } ?? "failed")
      try? info.write(toFile: path + ".txt", atomically: true, encoding: .utf8)
    }
  }

  /// Context text for the current position, as it would be sent (without asking anything).
  func saveContext(to path: String) {
    let snap = player.isaAssistantSnapshot()
    let name = self.name, tmdb = self.tmdb
    workQueue.async {
      let t0 = CACurrentMediaTime()
      let dialogue = ISAAssistantDialogue.gather(snap)
      let ms = (CACurrentMediaTime() - t0) * 1000
      let text = ISAAssistant.contextText(snap: snap, name: name, tmdb: tmdb, dialogue: dialogue, frameSent: false,
                                          lookup: nil, lookupError: nil, peopleQuestion: false)
      try? (text + String(format: "\n\n(dialogue read in %.0f ms)\n", ms)).write(toFile: path, atomically: true, encoding: .utf8)
    }
  }
}
