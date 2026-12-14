//
//  ISAAssistantHistory.swift
//  ISA Player
//
//  Isa's chat history (Beta): every conversation with at least one question is kept on this Mac
//  (Application Support/<bundle id>/Isa History, one small JSON file per chat, frames as small
//  JPEG thumbnails), newest first, at most 500 chats / 60 MB (oldest removed first). Nothing goes
//  to the cloud. "Save chat history" in Isa's settings turns it off.
//
//  The history page lives inside Isa's panel: search, chats grouped by day, a read-only view of a
//  chat with "Continue this chat" when its video is the one open, delete one, clear all.
//

import Cocoa

// MARK: - Stored chats

struct ISAHistorySource: Codable, Equatable { var url: String; var title: String? }

struct ISAHistoryMessage: Codable {
  var role: String          // user | assistant | notice
  var text: String
  var sources: [ISAHistorySource] = []
  var thumbnail: Data?      // small JPEG
  var frameTime: Double?
  var provider: String?
  var deep = false
  var note: String?
  var error: String?
}

struct ISAHistoryChat: Codable {
  var id: String
  var fileKey: String
  var title: String
  var fileName: String
  var created: Date
  var updated: Date
  var model: String?
  var messages: [ISAHistoryMessage]

  var firstQuestion: String { messages.first { $0.role == "user" }?.text ?? "" }

  func matches(_ query: String) -> Bool {
    let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !q.isEmpty else { return true }
    let words = q.lowercased().split(separator: " ")
    let hay = ([title, fileName] + messages.map { $0.text }).joined(separator: "\n").lowercased()
    return words.allSatisfy { hay.contains($0) }
  }
}

final class ISAAssistantHistory {
  static let shared = ISAAssistantHistory()

  static let maxChats = 500
  static let maxBytes = 60 * 1024 * 1024

  /// Every chat, newest first (loaded from disk on first use).
  private(set) var chats: [ISAHistoryChat] = []
  private var loaded = false
  private let io = DispatchQueue(label: "com.isaplayer.assistant.history", qos: .utility)
  /// Called on the main thread after a change.
  var onChange: (() -> Void)?

  /// Tests point this elsewhere (the self-test), or with the launch argument `-isaAssistantHistoryDir <path>`.
  var directoryOverride: URL?
  var directory: URL {
    if let directoryOverride { return directoryOverride }
    if let custom = UserDefaults.standard.string(forKey: "isaAssistantHistoryDir"), !custom.isEmpty {
      return URL(fileURLWithPath: custom, isDirectory: true)
    }
    return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent(Bundle.main.bundleIdentifier ?? "com.isaplayer.app", isDirectory: true)
      .appendingPathComponent("Isa History", isDirectory: true)
  }

  private func url(_ id: String) -> URL { directory.appendingPathComponent(id + ".json") }

  private static let encoder: JSONEncoder = {
    let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e
  }()
  private static let decoder: JSONDecoder = {
    let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d
  }()

  /// Reads every saved chat (once). Main thread.
  func load() {
    guard !loaded else { return }
    loaded = true
    let dir = directory
    let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
    chats = files.filter { $0.pathExtension == "json" }.compactMap { f in
      (try? Data(contentsOf: f)).flatMap { try? ISAAssistantHistory.decoder.decode(ISAHistoryChat.self, from: $0) }
    }.sorted { $0.updated > $1.updated }
  }

  /// Forget what was loaded (tests switch the folder).
  func reset() { loaded = false; chats = [] }

  /// Saves (or replaces) a chat. Main thread; the file is written in the background.
  func save(_ chat: ISAHistoryChat) {
    guard ISAAssistantSettings.saveHistory, chat.messages.contains(where: { $0.role == "user" }) else { return }
    load()
    chats.removeAll { $0.id == chat.id }
    chats.insert(chat, at: 0)
    let dir = directory, file = url(chat.id)
    guard let data = try? ISAAssistantHistory.encoder.encode(chat) else { return }
    io.async {
      try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
      try? data.write(to: file, options: .atomic)
    }
    prune()
    onChange?()
  }

  func delete(_ id: String) {
    load()
    chats.removeAll { $0.id == id }
    let file = url(id)
    io.async { try? FileManager.default.removeItem(at: file) }
    onChange?()
  }

  func clearAll() {
    load()
    let ids = chats.map { $0.id }
    chats = []
    let dir = directory
    io.async {
      for id in ids { try? FileManager.default.removeItem(at: dir.appendingPathComponent(id + ".json")) }
    }
    onChange?()
  }

  func chat(_ id: String) -> ISAHistoryChat? { load(); return chats.first { $0.id == id } }

  func search(_ query: String) -> [ISAHistoryChat] { load(); return chats.filter { $0.matches(query) } }

  /// Waits until every write has reached the disk (tests).
  func flush() { io.sync {} }

  /// Oldest first, until under the limits.
  private func prune() {
    var total = 0
    var keep: [ISAHistoryChat] = []
    var drop: [String] = []
    for c in chats {   // newest first
      let size = (try? ISAAssistantHistory.encoder.encode(c).count) ?? 0
      if keep.count < ISAAssistantHistory.maxChats && total + size <= ISAAssistantHistory.maxBytes {
        keep.append(c); total += size
      } else {
        drop.append(c.id)
      }
    }
    guard !drop.isEmpty else { return }
    chats = keep
    let dir = directory
    io.async { for id in drop { try? FileManager.default.removeItem(at: dir.appendingPathComponent(id + ".json")) } }
  }

  // MARK: Converting

  static func thumbnailData(_ image: NSImage) -> Data? {
    let w: CGFloat = 240
    let h = round(w * image.size.height / max(1, image.size.width))
    guard h > 0, let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w), pixelsHigh: Int(h), bitsPerSample: 8,
                                            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                            bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(x: 0, y: 0, width: w, height: h))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.62])
  }

  static func stored(_ m: ISAAssistantMessage) -> ISAHistoryMessage {
    let role: String
    switch m.role { case .user: role = "user"; case .assistant: role = "assistant"; case .notice: role = "notice" }
    return ISAHistoryMessage(role: role, text: m.text,
                             sources: m.sources.map { ISAHistorySource(url: $0.url, title: $0.title) },
                             thumbnail: m.thumbnail.flatMap(thumbnailData), frameTime: m.frameTime,
                             provider: m.provider, deep: m.deep, note: m.note, error: m.error)
  }

  static func live(_ h: ISAHistoryMessage) -> ISAAssistantMessage {
    let role: ISAAssistantMessage.Role = h.role == "user" ? .user : h.role == "notice" ? .notice : .assistant
    let m = ISAAssistantMessage(role: role, text: h.text)
    m.sources = h.sources.map { ISAAssistantSource(url: $0.url, title: $0.title) }
    m.thumbnail = h.thumbnail.flatMap { NSImage(data: $0) }
    m.frameTime = h.frameTime
    m.provider = h.provider
    m.deep = h.deep
    m.note = h.note
    m.error = h.error
    return m
  }

  // MARK: Days

  /// "Today", "Yesterday", "Monday", then "8 December" (with the year when not this year).
  static func dayTitle(_ date: Date, now: Date = Date()) -> String {
    let cal = Calendar.current
    if cal.isDate(date, inSameDayAs: now) { return "Today" }
    if let y = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(date, inSameDayAs: y) { return "Yesterday" }
    let days = cal.dateComponents([.day], from: cal.startOfDay(for: date), to: cal.startOfDay(for: now)).day ?? 99
    let f = DateFormatter()
    if days < 7 { f.dateFormat = "EEEE" }
    else if cal.component(.year, from: date) == cal.component(.year, from: now) { f.setLocalizedDateFormatFromTemplate("d MMMM") }
    else { f.setLocalizedDateFormatFromTemplate("d MMMM y") }
    return f.string(from: date)
  }

  static func timeText(_ date: Date) -> String {
    let f = DateFormatter()
    f.timeStyle = .short
    f.dateStyle = .none
    return f.string(from: date)
  }

  /// Chats in day groups, newest first.
  static func grouped(_ chats: [ISAHistoryChat], now: Date = Date()) -> [(String, [ISAHistoryChat])] {
    var out: [(String, [ISAHistoryChat])] = []
    for c in chats {
      let t = dayTitle(c.updated, now: now)
      if out.last?.0 == t { out[out.count - 1].1.append(c) } else { out.append((t, [c])) }
    }
    return out
  }
}

// MARK: - History page

/// The history inside Isa's panel: a list (search, day groups, rows) and one chat read-only.
final class ISAAssistantHistoryView: NSView, NSTextFieldDelegate, NSTextViewDelegate {
  var scale: CGFloat { didSet { applyScale() } }
  var textScale: CGFloat = 1 { didSet { reloadList(); if let c = openChat { show(c, animated: false) } } }
  /// The video open now, to offer "Continue this chat" and make frame times jump.
  var currentFileKey: () -> String = { "" }
  var onContinue: ((ISAHistoryChat) -> Void)?
  var onSeek: ((Double) -> Void)?
  var onBack: (() -> Void)?

  private let history = ISAAssistantHistory.shared
  private let searchBack = NSView()
  private let searchIcon = NSImageView()
  let searchField = NSTextField()
  private let listScroll = NSScrollView()
  private let listContent = ISAFlippedView()
  private let emptyLabel = NSTextField(labelWithString: "")
  private let clearAllButton = NSButton(title: "Clear all history", target: nil, action: nil)

  // One chat.
  private let detail = NSView()
  private let backButton = ISAPanelIconButton(symbol: "chevron.left", tip: "Back to history")
  private let detailTitle = NSTextField(labelWithString: "")
  private let detailDate = NSTextField(labelWithString: "")
  private let chatScroll = NSScrollView()
  private let chatView = NSTextView()
  private let continueButton = NSButton(title: "Continue this chat", target: nil, action: nil)
  private(set) var openChat: ISAHistoryChat?
  private var openMessages: [ISAAssistantMessage] = []
  private var rows: [ISAHistoryRow] = []

  /// Test hooks.
  var visibleRowTitles: [String] { rows.map { $0.chat.title + " | " + $0.chat.firstQuestion } }
  var emptyText: String { emptyLabel.isHidden ? "" : emptyLabel.stringValue }
  var detailText: String { chatView.string }
  var canContinue: Bool { !continueButton.isHidden }
  var debugFrames: String {
    var out = "self=\(frame) hidden=\(isHidden) list=\(listScroll.frame) hidden=\(listScroll.isHidden) content=\(listContent.frame) rows=\(rows.count)"
    if let r = rows.first { out += " row0=\(r.frame) sub=\(r.subviews.map { $0.frame })" }
    out += " detailHidden=\(detail.isHidden) chat=\(chatScroll.frame) chatView=\(chatView.frame) chars=\(chatView.string.count)"
    return out
  }

  init(scale: CGFloat) {
    self.scale = scale
    super.init(frame: .zero)
    wantsLayer = true

    searchBack.wantsLayer = true
    searchBack.layer?.backgroundColor = NSColor(white: 1, alpha: 0.08).cgColor
    searchBack.layer?.borderWidth = 1
    searchBack.layer?.borderColor = NSColor(white: 1, alpha: 0.1).cgColor
    addSubview(searchBack)
    searchIcon.contentTintColor = NSColor(white: 1, alpha: 0.5)
    addSubview(searchIcon)
    searchField.isBordered = false
    searchField.drawsBackground = false
    searchField.focusRingType = .none
    searchField.textColor = .white
    searchField.delegate = self
    searchField.cell?.isScrollable = true
    addSubview(searchField)

    listScroll.documentView = listContent
    listScroll.drawsBackground = false
    listScroll.hasVerticalScroller = true
    listScroll.scrollerStyle = .overlay
    listScroll.autohidesScrollers = true
    listScroll.borderType = .noBorder
    addSubview(listScroll)

    emptyLabel.alignment = .center
    emptyLabel.textColor = NSColor(white: 1, alpha: 0.45)
    addSubview(emptyLabel)

    clearAllButton.isBordered = false
    clearAllButton.target = self
    clearAllButton.action = #selector(clearAll)
    addSubview(clearAllButton)

    detail.isHidden = true
    detail.wantsLayer = true
    addSubview(detail)
    backButton.onClick = { [weak self] in self?.closeChat() }
    detailTitle.textColor = .white
    detailTitle.lineBreakMode = .byTruncatingTail
    detailDate.textColor = NSColor(white: 1, alpha: 0.45)
    chatView.isEditable = false
    chatView.isSelectable = true
    chatView.drawsBackground = false
    chatView.delegate = self
    chatView.linkTextAttributes = [.cursor: NSCursor.pointingHand]
    chatView.isVerticallyResizable = true
    chatView.minSize = .zero
    chatView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
    chatView.autoresizingMask = [.width]
    chatView.textContainer?.widthTracksTextView = true
    chatScroll.documentView = chatView
    chatScroll.drawsBackground = false
    chatScroll.hasVerticalScroller = true
    chatScroll.scrollerStyle = .overlay
    chatScroll.autohidesScrollers = true
    chatScroll.borderType = .noBorder
    continueButton.isBordered = false
    continueButton.wantsLayer = true
    continueButton.target = self
    continueButton.action = #selector(continueChat)
    for v in [backButton, detailTitle, detailDate, chatScroll, continueButton] as [NSView] { detail.addSubview(v) }

    history.onChange = { [weak self] in self?.reloadList() }
    applyScale()
  }

  required init?(coder: NSCoder) { fatalError() }

  private func applyScale() {
    let s = scale
    searchField.font = .systemFont(ofSize: round(13 * s))
    searchField.placeholderString = "Search chats"
    searchField.placeholderAttributedString = NSAttributedString(string: "Search chats", attributes: [
      .foregroundColor: NSColor(white: 1, alpha: 0.45), .font: NSFont.systemFont(ofSize: round(13 * s))])
    searchIcon.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)?
      .withSymbolConfiguration(.init(pointSize: round(12 * s), weight: .medium))
    emptyLabel.font = .systemFont(ofSize: round(12.5 * s))
    clearAllButton.attributedTitle = NSAttributedString(string: "Clear all history", attributes: [
      .foregroundColor: NSColor(srgbRed: 1, green: 0.58, blue: 0.52, alpha: 0.85), .font: NSFont.systemFont(ofSize: round(11.5 * s))])
    backButton.iconSize = round(14 * s)
    detailTitle.font = .systemFont(ofSize: round(13.5 * s), weight: .semibold)
    detailDate.font = .systemFont(ofSize: round(11 * s))
    continueButton.attributedTitle = NSAttributedString(string: "Continue this chat", attributes: [
      .foregroundColor: NSColor.white, .font: NSFont.systemFont(ofSize: round(12.5 * s), weight: .semibold)])
    continueButton.layer?.backgroundColor = ISAControlBar.accentHot.withAlphaComponent(0.85).cgColor
    reloadList()
    needsLayout = true
  }

  /// Shown: fresh list, search cleared.
  func reload() {
    history.load()
    searchField.stringValue = ""
    closeChat(animated: false)
    reloadList()
  }

  func controlTextDidChange(_ obj: Notification) { reloadList() }

  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    if selector == #selector(cancelOperation(_:)) {
      if !searchField.stringValue.isEmpty { searchField.stringValue = ""; reloadList() } else { onBack?() }
      return true
    }
    if selector == #selector(insertNewline(_:)) { if let first = rows.first { open(first.chat) }; return true }
    return false
  }

  /// Rebuilds the rows for the search text.
  func reloadList() {
    listContent.subviews.forEach { $0.removeFromSuperview() }
    rows = []
    let query = searchField.stringValue
    let found = history.search(query)
    let s = scale
    let w = max(100, listScroll.contentSize.width)
    var y: CGFloat = round(2 * s)
    for (day, chats) in ISAAssistantHistory.grouped(found) {
      let header = NSTextField(labelWithString: day.uppercased())
      header.font = .systemFont(ofSize: round(10.5 * s), weight: .semibold)
      header.textColor = NSColor(white: 1, alpha: 0.42)
      header.frame = NSRect(x: round(8 * s), y: y + round(8 * s), width: w - round(16 * s), height: round(14 * s))
      listContent.addSubview(header)
      y += round(26 * s)
      for c in chats {
        let row = ISAHistoryRow(chat: c, scale: s)
        row.onOpen = { [weak self] in self?.open(c) }
        row.onDelete = { [weak self] in self?.history.delete(c.id) }
        let h = row.height
        row.frame = NSRect(x: 0, y: y, width: w, height: h)
        listContent.addSubview(row)
        row.needsLayout = true
        rows.append(row)
        y += h + round(2 * s)
      }
    }
    listContent.frame = NSRect(x: 0, y: 0, width: w, height: max(y + round(8 * s), listScroll.contentSize.height))
    let none = found.isEmpty
    emptyLabel.isHidden = !none
    emptyLabel.stringValue = history.chats.isEmpty ? "No chats yet. Your questions to Isa will appear here."
                                                    : "No chats match “\(query.trimmingCharacters(in: .whitespaces))”."
    clearAllButton.isHidden = history.chats.isEmpty
    needsLayout = true
  }

  override func layout() {
    super.layout()
    let s = scale
    let pad = round(14 * s)
    let w = bounds.width, h = bounds.height
    // List.
    let sh = round(30 * s)
    searchBack.frame = NSRect(x: pad, y: h - sh - round(4 * s), width: w - 2 * pad, height: sh)
    searchBack.layer?.cornerRadius = sh / 2
    let ih = round(16 * s)
    searchIcon.frame = NSRect(x: pad + round(10 * s), y: searchBack.frame.midY - ih / 2, width: ih, height: ih)
    let fh = ceil(searchField.intrinsicContentSize.height)
    searchField.frame = NSRect(x: searchIcon.frame.maxX + round(6 * s), y: searchBack.frame.midY - fh / 2,
                               width: searchBack.frame.maxX - searchIcon.frame.maxX - round(16 * s), height: fh)
    let bh = round(28 * s)
    clearAllButton.frame = NSRect(x: pad, y: round(4 * s), width: w - 2 * pad, height: bh)
    let bottom = clearAllButton.isHidden ? round(6 * s) : bh + round(8 * s)
    let oldW = listScroll.contentSize.width
    listScroll.frame = NSRect(x: pad - round(6 * s), y: bottom, width: w - 2 * pad + round(12 * s),
                              height: max(40, searchBack.frame.minY - round(8 * s) - bottom))
    if abs(listScroll.contentSize.width - oldW) > 0.5 { DispatchQueue.main.async { [weak self] in self?.reloadList() } }
    let eh = ceil(emptyLabel.intrinsicContentSize.height)
    emptyLabel.frame = NSRect(x: pad, y: listScroll.frame.midY, width: w - 2 * pad, height: eh)
    emptyLabel.cell?.wraps = true
    emptyLabel.maximumNumberOfLines = 2
    emptyLabel.frame.size.height = ceil(emptyLabel.sizeThatFits(NSSize(width: w - 2 * pad, height: 100)).height)

    // One chat.
    detail.frame = bounds
    let b = round(28 * s)
    backButton.frame = NSRect(x: pad - round(6 * s), y: h - b - round(2 * s), width: b, height: b)
    let th = ceil(detailTitle.intrinsicContentSize.height)
    detailTitle.frame = NSRect(x: backButton.frame.maxX + round(4 * s), y: backButton.frame.midY - th / 2 + round(1 * s),
                               width: w - backButton.frame.maxX - pad - round(80 * s), height: th)
    let dw = round(110 * s)
    let dh = ceil(detailDate.intrinsicContentSize.height)
    detailDate.alignment = .right
    detailDate.frame = NSRect(x: w - pad - dw, y: backButton.frame.midY - dh / 2, width: dw, height: dh)
    let ch = round(32 * s)
    continueButton.frame = NSRect(x: pad, y: round(2 * s), width: w - 2 * pad, height: ch)
    continueButton.layer?.cornerRadius = ch / 2
    let chatBottom = continueButton.isHidden ? round(4 * s) : ch + round(10 * s)
    let oldChatW = chatScroll.contentSize.width
    chatScroll.frame = NSRect(x: pad - round(4 * s), y: chatBottom, width: w - 2 * pad + round(8 * s),
                              height: max(40, backButton.frame.minY - round(6 * s) - chatBottom))
    chatView.textContainerInset = NSSize(width: round(4 * s), height: round(6 * s))
    chatView.frame.size.width = chatScroll.contentSize.width
    if abs(chatScroll.contentSize.width - oldChatW) > 0.5, let c = openChat {
      DispatchQueue.main.async { [weak self] in self?.show(c, animated: false) }
    }
  }

  // MARK: Opening one chat

  func open(_ chat: ISAHistoryChat) { show(chat, animated: true) }

  private func show(_ chat: ISAHistoryChat, animated: Bool) {
    let first = openChat?.id != chat.id
    openChat = chat
    openMessages = chat.messages.map(ISAAssistantHistory.live)
    detailTitle.stringValue = chat.title
    let f = DateFormatter()
    f.setLocalizedDateFormatFromTemplate("d MMM, j:mm")
    detailDate.stringValue = f.string(from: chat.updated)
    let same = chat.fileKey == currentFileKey()
    continueButton.isHidden = !same
    continueButton.toolTip = same ? nil : "Open this video to continue the chat"
    renderChat(seekable: same)
    if first && animated { slide(toDetail: true) } else { detail.isHidden = false; setListHidden(true) }
    needsLayout = true
    layoutSubtreeIfNeeded()
    chatView.scrollToBeginningOfDocument(nil)
  }

  private func renderChat(seekable: Bool) {
    let width = max(100, chatScroll.contentSize.width - 2 * chatView.textContainerInset.width - 10)
    var r = ISAAssistantChatRenderer(scale: textScale, width: width)
    r.readOnly = true
    r.seekable = seekable
    chatView.textStorage?.setAttributedString(r.render(openMessages))
    chatView.sizeToFit()
  }

  func closeChat(animated: Bool = true) {
    guard openChat != nil else { detail.isHidden = true; setListHidden(false); return }
    openChat = nil
    if animated { slide(toDetail: false) } else { detail.isHidden = true; setListHidden(false) }
    window?.makeFirstResponder(searchField)
  }

  private func setListHidden(_ hidden: Bool) {
    for v in [searchBack, searchIcon, searchField, listScroll] as [NSView] { v.isHidden = hidden }
    clearAllButton.isHidden = hidden || history.chats.isEmpty
    emptyLabel.isHidden = hidden || !rows.isEmpty
  }

  /// A short push, the same motion as moving between pages in macOS.
  private func slide(toDetail: Bool) {
    let push = CATransition()
    push.type = .push
    push.subtype = toDetail ? .fromRight : .fromLeft
    push.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.22
    push.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.25, 1)
    layer?.add(push, forKey: "isa.historyPush")
    detail.isHidden = !toDetail
    setListHidden(toDetail)
  }

  @objc private func continueChat() {
    guard let c = openChat, c.fileKey == currentFileKey() else { return }
    onContinue?(c)
  }

  @objc private func clearAll() {
    guard let window else { history.clearAll(); return }
    let alert = NSAlert()
    alert.messageText = "Clear all of Isa's history?"
    alert.informativeText = "Every saved chat (\(history.chats.count)) is deleted from this Mac. This can't be undone."
    alert.addButton(withTitle: "Clear All")
    alert.addButton(withTitle: "Cancel")
    alert.buttons.first?.hasDestructiveAction = true
    alert.beginSheetModal(for: window) { [weak self] response in
      if response == .alertFirstButtonReturn { self?.history.clearAll() }
    }
  }

  func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
    let url = (link as? URL) ?? (link as? String).flatMap(URL.init(string:))
    guard let url else { return true }
    if url.scheme == "isa-action" {
      let value = url.lastPathComponent
      switch url.host {
      case "sources":
        if let i = Int(value), openMessages.indices.contains(i) {
          openMessages[i].sourcesOpen.toggle()
          renderChat(seekable: openChat?.fileKey == currentFileKey())
        }
      case "seek":
        if let t = Double(value), openChat?.fileKey == currentFileKey() { onSeek?(t) }
      default: break
      }
      return true
    }
    if ["http", "https"].contains(url.scheme?.lowercased() ?? "") { NSWorkspace.shared.open(url) }
    return true
  }

  override func mouseDown(with event: NSEvent) {}
  override func scrollWheel(with event: NSEvent) { super.scrollWheel(with: event) }
}

/// One chat in the list: title, first question, time; delete on hover.
final class ISAHistoryRow: NSView {
  let chat: ISAHistoryChat
  var onOpen: (() -> Void)?
  var onDelete: (() -> Void)?
  private let title = NSTextField(labelWithString: "")
  private let preview = NSTextField(labelWithString: "")
  private let time = NSTextField(labelWithString: "")
  private let delete = ISAPanelIconButton(symbol: "trash", tip: "Delete this chat")
  private let scale: CGFloat
  private var hovering = false { didSet { update() } }

  var height: CGFloat { round(50 * scale) }

  init(chat: ISAHistoryChat, scale: CGFloat) {
    self.chat = chat
    self.scale = scale
    super.init(frame: .zero)
    wantsLayer = true
    layer?.cornerRadius = round(9 * scale)
    title.stringValue = chat.title
    title.font = .systemFont(ofSize: round(12.5 * scale), weight: .semibold)
    title.textColor = NSColor(white: 1, alpha: 0.92)
    title.lineBreakMode = .byTruncatingTail
    preview.stringValue = chat.firstQuestion.replacingOccurrences(of: "\n", with: " ")
    preview.font = .systemFont(ofSize: round(11.5 * scale))
    preview.textColor = NSColor(white: 1, alpha: 0.58)
    preview.lineBreakMode = .byTruncatingTail
    time.stringValue = ISAAssistantHistory.timeText(chat.updated)
    time.font = .monospacedDigitSystemFont(ofSize: round(10.5 * scale), weight: .regular)
    time.textColor = NSColor(white: 1, alpha: 0.4)
    time.alignment = .right
    delete.iconSize = round(12 * scale)
    delete.isHidden = true
    delete.onClick = { [weak self] in self?.onDelete?() }
    for v in [title, preview, time, delete] as [NSView] { addSubview(v) }
    setAccessibilityRole(.button)
    setAccessibilityLabel("\(chat.title): \(chat.firstQuestion)")
    toolTip = chat.fileName
  }

  required init?(coder: NSCoder) { fatalError() }

  override func layout() {
    super.layout()
    let s = scale, w = bounds.width, h = bounds.height
    let x = round(10 * s)
    let right = round(64 * s)
    let th = ceil(title.intrinsicContentSize.height), ph = ceil(preview.intrinsicContentSize.height)
    let top = (h - th - ph - round(2 * s)) / 2
    // Flipped parent, but this view isn't: y from the bottom.
    title.frame = NSRect(x: x, y: h - top - th, width: w - x - right, height: th)
    preview.frame = NSRect(x: x, y: title.frame.minY - round(2 * s) - ph, width: w - 2 * x, height: ph)
    let tw = round(56 * s), tt = ceil(time.intrinsicContentSize.height)
    time.frame = NSRect(x: w - x - tw, y: title.frame.midY - tt / 2, width: tw, height: tt)
    let b = round(24 * s)
    delete.frame = NSRect(x: w - x - b + round(4 * s), y: title.frame.midY - b / 2, width: b, height: b)
  }

  private func update() {
    layer?.backgroundColor = NSColor(white: 1, alpha: hovering ? 0.08 : 0).cgColor
    delete.isHidden = !hovering
    time.isHidden = hovering
  }

  override func updateTrackingAreas() {
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
  }

  override func mouseEntered(with event: NSEvent) { hovering = true }
  override func mouseExited(with event: NSEvent) { hovering = false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) {}
  override func mouseUp(with event: NSEvent) {
    let p = convert(event.locationInWindow, from: nil)
    guard bounds.contains(p), !delete.frame.contains(p) else { return }
    onOpen?()
  }
}
