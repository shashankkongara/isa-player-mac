//
//  ISAControlBar.swift
//  ISA Player
//
//  The on-screen playback controls at the bottom of the picture. How they look (four layouts, colours,
//  sizes, which buttons) is chosen in Settings > Playback Bar: ISABarDesign holds the choice,
//  ISABarFace draws it, and this file connects it to the player: buttons, panels, the seek bar's
//  picture (ISAPreviews) and the test hooks.
//
//  Three big see-through buttons can also be shown in the middle of the picture (ISACenterControls,
//  at the end of this file; off by default).
//
//  Every size is worked out from the window's width, so the bar is compact in a small window and
//  large full screen on a big monitor, and follows the window between screens.
//
//  `defaults write <bundle id> isaModernControls -bool NO` brings back ISA Player's floating panel.
//

import Cocoa

// MARK: - Preview above the seek bar

final class ISASeekPreviewView: NSView {
  private let imageLayer = CALayer()
  private let label = NSTextField(labelWithString: "")
  private let fetching = NSProgressIndicator()

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.masksToBounds = false
    imageLayer.backgroundColor = NSColor(white: 0.08, alpha: 0.92).cgColor
    imageLayer.contentsGravity = .resizeAspectFill
    imageLayer.masksToBounds = true
    imageLayer.borderColor = NSColor(white: 1, alpha: 0.9).cgColor
    imageLayer.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull(), "opacity": NSNull()]
    layer?.addSublayer(imageLayer)
    layer?.shadowColor = NSColor.black.cgColor
    layer?.shadowOpacity = 0.6
    layer?.shadowRadius = 12
    layer?.shadowOffset = CGSize(width: 0, height: -3)

    label.alignment = .center
    label.textColor = .white
    label.maximumNumberOfLines = 2
    label.lineBreakMode = .byTruncatingTail
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(white: 0, alpha: 0.9)
    shadow.shadowBlurRadius = 4
    label.shadow = shadow
    addSubview(label)

    fetching.style = .spinning
    fetching.controlSize = .small
    fetching.isDisplayedWhenStopped = false
    fetching.appearance = NSAppearance(named: .darkAqua)
    addSubview(fetching)
  }

  required init?(coder: NSCoder) { fatalError() }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// - Parameters:
  ///   - image: the picture, or nil when none is saved yet (only the time shows).
  ///   - pending: the exact picture is still being fetched.
  ///   - pictureSize: size of the picture area in points.
  func show(image: CGImage?, pending: Bool, text: String, pictureSize: NSSize, scale: CGFloat, hasPicture: Bool) {
    let labelHeight = ceil((text.contains("\n") ? 2.5 : 1.35) * 15 * scale)
    let gap = 6 * scale
    label.font = .monospacedDigitSystemFont(ofSize: 15 * scale, weight: .semibold)
    label.stringValue = text
    let pictureHeight = hasPicture ? pictureSize.height : 0
    setFrameSize(NSSize(width: pictureSize.width, height: pictureHeight + gap + labelHeight))
    label.frame = NSRect(x: 0, y: 0, width: pictureSize.width, height: labelHeight)
    imageLayer.isHidden = !hasPicture
    imageLayer.frame = NSRect(x: 0, y: labelHeight + gap, width: pictureSize.width, height: pictureHeight)
    imageLayer.cornerRadius = 7 * scale
    imageLayer.borderWidth = max(1.5, 2 * scale)
    imageLayer.contentsScale = window?.backingScaleFactor ?? 2
    imageLayer.contents = image
    imageLayer.opacity = image != nil && pending ? 0.82 : 1
    layer?.shadowOpacity = hasPicture ? 0.6 : 0
    if hasPicture && pending {
      fetching.frame = NSRect(x: pictureSize.width - 24, y: labelHeight + gap + pictureHeight - 24, width: 16, height: 16)
      fetching.startAnimation(nil)
    } else {
      fetching.stopAnimation(nil)
    }
  }
}

// MARK: - The bar

final class ISAControlBar: NSView {
  static var enabled: Bool = UserDefaults.standard.object(forKey: "isaModernControls") as? Bool ?? true
  /// The accent chosen for the bar, also used for ticks and switches in the panels.
  static var accent: NSColor { (ISATheme.palette ?? ISABarDesign.palette).mid }
  static var accentHot: NSColor { ISATheme.character == nil ? ISABarDesign.palette.solid : ISASkin.accent }

  unowned let mainWindow: MainWindowController
  private var player: PlayerCore { mainWindow.player }

  let face = ISABarFace(design: ISABarDesign.layout, style: ISABarDesign.current)
  var seekBar: ISABarSlider { face.seekBar }
  let previewView = ISASeekPreviewView(frame: .zero)
  /// Back 15 s / play / forward 15 s in the middle of the picture.
  let center: ISACenterControls? = ISACenterControls(frame: .zero)
  private lazy var filmInfo = ISABarInfo(player: player)

  private func button(_ item: ISABarItem) -> ISABarButton { face.items[item]! }
  private var barsButton: ISABarButton { button(.fill) }
  private var assistantButton: ISABarButton { button(.isa) }
  /// Anchor of a panel whose button isn't on the bar.
  private let pointerAnchor = ISABarPassthroughView(frame: NSRect(x: 0, y: 0, width: 1, height: 1))

  private(set) var scale: CGFloat = 1
  private var hoverFraction: Double?
  private var pendingSeek: PendingSeek?
  /// A spot the player was sent to but hasn't reached: the knob waits there. It counts as reached within `near`
  /// seconds, and after `limit` seconds the film's real position shows in any case.
  private struct PendingSeek { let fraction: Double; let at: CFTimeInterval; var near = 8.0; var limit = 4.0 }
  private var showRemaining: Bool { UserDefaults.standard.object(forKey: "isaShowRemainingTime") as? Bool ?? true }

  /// Scale of the panels and of Isa for a window `width` points wide (the bar's own: ISABarFace).
  static func scale(forWidth width: CGFloat) -> CGFloat { min(2.0, max(0.8, width / 1150)) }
  static func height(forWidth width: CGFloat) -> CGFloat {
    ISABarFace.height(forWidth: width, design: ISABarDesign.layout, style: ISABarDesign.current)
  }

  init(mainWindow: MainWindowController) {
    self.mainWindow = mainWindow
    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    face.frame = bounds
    face.autoresizingMask = [.width, .height]
    addSubview(face)
    addSubview(pointerAnchor)
    face.tipsAllowed = { [weak self] in self?.isPanelOpen != true && ISAControlBar.namesOnHover }
    for label in [face.elapsedLabel, face.remainingLabel] {
      label.addGestureRecognizer(NSClickGestureRecognizer(target: self, action: #selector(toggleRemaining)))
    }
    face.remainingLabel.toolTip = "Click to switch between time left and total length"
    seekBar.onHover = { [unowned self] f in hoverFraction = f; face.hideTip(); updatePreview() }
    seekBar.onDrag = { [unowned self] f in hoverFraction = f; updatePreview(); updateTimes() }
    seekBar.onCommit = { [unowned self] f in
      guard player.info.state.active, let duration = player.info.videoDuration?.second, duration > 0 else { return }
      // Key frame seek: instant, also on a network drive. (Arrow keys still step exactly.)
      // Sent without waiting: on a network drive a seek can take a moment, and the bar (and the
      // whole window) must not stop moving meanwhile.
      jump(to: player.isaPreviews.landingTime(for: duration * f) ?? duration * f, exact: false)
      updatePreview()
    }
    seekBar.onRightClick = { [unowned self] f, p in showSceneMenu(at: f, windowPoint: p) }

    face.volumeSlider.onDrag = { [unowned self] f in player.setVolume(f * maxVolume) }
    face.volumeSlider.onCommit = { [unowned self] f in player.setVolume(f * maxVolume) }

    let actions: [(ISABarButton, Selector)] = [
      (face.playButton, #selector(playPause)), (face.backButton, #selector(skipBack)), (face.forwardButton, #selector(skipForward)),
      (face.muteButton, #selector(mute)), (button(.speed), #selector(showSpeedPanel)), (button(.audio), #selector(showAudioPanel)),
      (button(.subtitles), #selector(showSubtitlePanel)), (button(.settings), #selector(showSettingsPanel)),
      (button(.isa), #selector(toggleAssistant)), (button(.fill), #selector(toolbar(_:))),
      (button(.fullScreen), #selector(toolbar(_:))), (button(.next), #selector(playNext)), (button(.pip), #selector(togglePIP)),
      (button(.scenes), #selector(toggleScene)),
    ]
    for (b, action) in actions { b.target = self; b.action = action }
    button(.scenes).onRightClick = { [unowned self] in showScenes() }
    if let center {
      center.buttons.forEach { $0.target = self }
      center.backButton.action = #selector(skipBack)
      center.playButton.action = #selector(playPause)
      center.forwardButton.action = #selector(skipForward)
    }
    // The wheel over the Fill screen button zooms in and out smoothly.
    barsButton.onScroll = { [weak self] event in
      guard let self else { return }
      self.mainWindow.showUI()
      // Away from you zooms in, whatever the scroll direction setting.
      var amount = Double(event.scrollingDeltaY)
      if event.isDirectionInvertedFromDevice { amount = -amount }
      if amount == 0 { return }
      self.player.isaZoomScroll(amount, precise: event.hasPreciseScrollingDeltas)
      self.refresh()
    }

    previewView.isHidden = true
    player.isaPreviews.onUpdate = { [weak self] in
      guard let self, self.hoverFraction != nil else { return }
      self.updatePreview()
    }
    designObserver = NotificationCenter.default.addObserver(forName: .isaBarDesignChanged, object: nil, queue: .main) { [weak self] _ in
      self?.designChanged()
    }
    skipSettingsChanged()
  }

  private var designObserver: NSObjectProtocol?
  deinit { if let designObserver { NotificationCenter.default.removeObserver(designObserver) } }

  /// Another layout, colour, size … was chosen (here, in another window's panel or in Settings).
  private func designChanged() {
    face.set(design: ISABarDesign.layout, style: ISABarDesign.current)
    mainWindow.isaUpdateControlBarHeight()
    center?.settingsChanged()
    needsLayout = true
    refresh()
  }

  required init?(coder: NSCoder) { fatalError() }

  private var maxVolume: Double { max(100, Double(Preference.integer(for: .maxVolume))) }

  // The bar swallows clicks between its buttons, so they don't pause the film or drag the window.
  override func mouseDown(with event: NSEvent) {}
  override func mouseUp(with event: NSEvent) {}
  override func mouseDragged(with event: NSEvent) {}
  // A right click anywhere on the bar opens the quick settings (there needn't be a button for them).
  override func rightMouseDown(with event: NSEvent) {}
  override func rightMouseUp(with event: NSEvent) {
    pointerAnchor.setFrameOrigin(convert(event.locationInWindow, from: nil))
    showSettingsPanel()
  }

  /// The part of the bar that belongs to it; beside and above a floating panel the film gets the clicks.
  var mouseArea: NSView { face.zone }

  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let hit = super.hitTest(point) else { return nil }
    if hit !== self, hit !== face { return hit }
    return face.zone.frame.contains(convert(point, from: superview)) ? self : nil
  }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }

  // MARK: Actions

  /// Sends the film to `target` seconds; the knob goes there at once and waits.
  func jump(to target: Double, exact: Bool) {
    guard player.info.state.active, let duration = player.info.videoDuration?.second, duration > 0 else { return }
    let away = abs(target - (player.info.videoPosition?.second ?? 0))
    seekBar.value = target / duration
    pendingSeek = PendingSeek(fraction: target / duration, at: CACurrentMediaTime(), near: min(8, max(0.5, away * 0.4)))
    player.info.isaSeek = (target, CACurrentMediaTime())
    player.mpv.asyncCommand(.seek, args: [String(format: "%.3f", target), exact ? "absolute+exact" : "absolute+keyframes"], checkError: false,
                            replyUserdata: 0)
  }

  @objc private func playPause() { player.info.state == .paused ? player.resume() : player.pause() }
  @objc private func skipBack() { skip(-ISACenterControls.skipSeconds) }
  @objc private func skipForward() { skip(ISACenterControls.skipSeconds) }
  private func skip(_ seconds: Double) {
    skipped(by: seconds)
    player.seek(relativeSecond: seconds, option: .relative)
  }

  /// Show a skip (these buttons, the arrow keys) on the bar at once: the knob leaps there.
  func skipped(by seconds: Double) {
    guard player.info.state.active, let duration = player.info.videoDuration?.second, duration > 0, !seekBar.isDragging,
          abs(seconds) >= 1 else { return }
    let from = pendingSeek?.fraction ?? (player.info.videoPosition?.second ?? 0) / duration
    let target = min(1, max(0, from + seconds / duration))
    seekBar.leap(to: target, seconds: Int(seconds.rounded()))
    (seconds < 0 ? face.backButton : face.forwardButton).turn(seconds < 0 ? 55 : -55)
    pendingSeek = PendingSeek(fraction: target, at: CACurrentMediaTime(), near: min(8, abs(seconds) * 0.4), limit: 1.5)
    refresh()
  }

  /// The name over a button the mouse rests on (off unless switched on in Settings).
  static var namesOnHover: Bool {
    get { UserDefaults.standard.bool(forKey: "isaBarNames") }
    set { UserDefaults.standard.set(newValue, forKey: "isaBarNames") }
  }
  @objc private func mute() { player.toggleMute() }
  @objc private func playNext() { player.navigateInPlaylist(nextMedia: true) }
  @objc private func togglePIP() {
    if mainWindow.pipStatus == .inPIP { mainWindow.exitPIP() } else if mainWindow.pipStatus == .notInPIP { mainWindow.enterPIP() }
  }

  /// Skip length / centre button settings changed (Settings panel).
  func skipSettingsChanged() {
    center?.settingsChanged()
    refresh()
  }

  @objc private func toolbar(_ sender: ISABarButton) {
    // MainWindowController's own handler: it reads the tag and anchors menus to the view.
    let proxy = NSButton(frame: sender.bounds)
    proxy.tag = sender.tag
    proxy.isBordered = false
    proxy.title = ""
    proxy.isTransparent = true
    sender.addSubview(proxy)
    mainWindow.toolBarButtonAction(proxy)
    DispatchQueue.main.async { proxy.removeFromSuperview() }
  }

  @objc private func toggleRemaining() {
    UserDefaults.standard.set(!showRemaining, forKey: "isaShowRemainingTime")
    updateTimes()
  }

  // MARK: Panels (audio, subtitles, speed)

  private(set) var panel: ISAMenuPanel?
  var isPanelOpen: Bool { panel.map { !$0.isClosing } ?? false }

  func closePanel(animated: Bool = true) { panel?.close(animated: animated) }

  /// `spot`: opens there (a point in the bar) instead of over its button.
  private func open(_ title: String, _ sections: [ISAMenuPanel.Section], from item: ISABarItem, at spot: NSPoint? = nil,
                    rebuild: (() -> [ISAMenuPanel.Section])? = nil) {
    let wasSame = panelItem == item && isPanelOpen
    closePanel(animated: !wasSame)
    guard !wasSame, let host = superview else { return }
    let p = ISAMenuPanel(title: title, sections: sections, scale: scale)
    p.rebuild = rebuild
    p.fitsRows = item == .scenes
    p.startsAtTop = item == .scenes
    let b = button(item)
    p.onClose = { [weak self, weak p] in
      guard let self, self.panel === p else { return }
      self.panel = nil
      self.panelItem = nil
      b.isOn = item == .scenes && self.face.state.marking
      self.face.panelCovers(nil)
      self.refresh()
    }
    panel = p
    panelItem = item
    // The star is lit while a scene is being marked, and only then.
    if item != .scenes { b.isOn = true } else { refresh() }
    hidePreview()
    face.hideTip()
    if let spot { pointerAnchor.setFrameOrigin(spot) }
    let atPointer = b.isHidden || spot != nil
    if b.isHidden, pointerAnchor.frame.origin == .zero { pointerAnchor.setFrameOrigin(NSPoint(x: bounds.midX, y: 0)) }
    p.show(in: host, above: atPointer ? pointerAnchor : b, floor: { [face] x in
      let left = face.convert(NSPoint(x: x.lowerBound, y: 0), from: host).x
      let covered = left...(left + x.upperBound - x.lowerBound)
      face.panelCovers(covered)
      // The marks on the seek bar stay in view under the list of scenes.
      return host.convert(NSPoint(x: 0, y: face.panelFloor(over: covered) + (item == .scenes ? 5 : 0)), from: face).y
    })
    pointerAnchor.setFrameOrigin(.zero)
  }
  /// The button the open panel belongs to.
  private var panelItem: ISABarItem?

  /// A track's name for the panels: its language (or title), and the details under it.
  private func describe(_ track: MPVTrack) -> (String, String?) {
    var main = track.readableLanguage.flatMap { track.lang == "und" ? nil : $0 } ?? ""
    var details: [String] = []
    if let title = track.title, !title.isEmpty {
      if main.isEmpty { main = title } else if title.lowercased() != main.lowercased() { details.append(title) }
    }
    if main.isEmpty { main = "Track \(track.id)" }
    if let codec = track.codec {
      let names = ["subrip": "SRT", "hdmv_pgs_subtitle": "PGS", "dvd_subtitle": "DVD", "webvtt": "WebVTT",
                   "mov_text": "Text", "eac3": "Dolby Digital Plus", "ac3": "Dolby Digital", "truehd": "Dolby TrueHD",
                   "dts": "DTS", "aac": "AAC", "opus": "Opus", "flac": "FLAC", "mp3": "MP3", "pcm_s16le": "PCM",
                   "pcm_s24le": "PCM"]
      details.append(names[codec.lowercased()] ?? codec.uppercased())
    }
    if track.type == .audio, let ch = track.demuxChannelCount {
      details.append([1: "Mono", 2: "Stereo", 6: "5.1", 8: "7.1"][ch] ?? "\(ch) ch")
    }
    if track.isForced { details.append("Forced") }
    if track.isExternal { details.append("File") }
    return (main, details.isEmpty ? nil : details.joined(separator: " · "))
  }

  /// For the bar's boxes: "Telugu (India)" → "Telugu".
  private func shortName(_ track: MPVTrack) -> String {
    let name = describe(track).0
    let short = name.replacingOccurrences(of: #"\s*\([^)]*\)"#, with: "", options: .regularExpression)
    return short.isEmpty ? name : short
  }

  @objc private func showAudioPanel() {
    let tracks = player.info.audioTracks
    let items: [ISAMenuPanel.Item] = tracks.map { track in
      let (title, detail) = describe(track)
      return .init(title: title, detail: detail, checked: track.id == player.info.aid) { [weak self] in
        self?.player.setTrack(track.id, forType: .audio)
      }
    }
    let empty = [ISAMenuPanel.Item(title: "No audio tracks", action: {})]
    open("Audio", [.init(items: items.isEmpty ? empty : items)], from: .audio)
  }

  @objc private func showSubtitlePanel() {
    let info = player.info
    var tracks: [ISAMenuPanel.Item] = [.init(title: "Off", checked: info.sid == 0) { [weak self] in
      self?.player.setTrack(0, forType: .sub)
    }]
    for track in info.subTracks {
      let (title, detail) = describe(track)
      tracks.append(.init(title: title, detail: detail, checked: track.id == info.sid) { [weak self] in
        self?.player.setTrack(track.id, forType: .sub)
      })
    }
    // Subtitle files in the film's folder that aren't loaded yet.
    let loaded = Set(info.subTracks.compactMap { $0.externalFilename })
    let files = info.currentSubsInfo.filter { !loaded.contains($0.path) }
      .sorted { $0.filename.localizedStandardCompare($1.filename) == .orderedAscending }
      .map { file in ISAMenuPanel.Item(title: "\(file.filename).\(file.ext)", symbol: "doc.text") { [weak self] in
        self?.player.loadExternalSubFile(file.url)
      } }
    let w = mainWindow
    let generating = player.isaAutoSubtitles.isRunning
    let more: [ISAMenuPanel.Item] = [
      .init(title: "English from SubtitleCat", symbol: "globe") { [weak self] in self?.player.isaSubtitleCat.search() },
      .init(title: generating ? "Stop generating subtitles" : "Generate English subtitles",
            detail: generating ? nil : "Made on this Mac from the audio", symbol: generating ? "stop.circle" : "waveform") { [weak self] in
        self?.player.isaAutoSubtitles.toggle()
      },
      .init(title: "Search online…", symbol: "magnifyingglass") { w.isaSearchSubtitlesOnline(NSMenuItem()) },
      .init(title: "Load a subtitle file…", symbol: "folder") { w.menuActionHandler.menuLoadExternalSub(NSMenuItem()) },
      .init(title: "Subtitle style…", symbol: "textformat.size") { w.isaShowSubtitleStyle(NSMenuItem()) },
    ]
    open("Subtitles", [.init(items: tracks), .init(title: "In this folder", items: files), .init(title: "More", items: more)],
         from: .subtitles)
  }

  // MARK: Favorite scenes

  /// The star: starts a scene, and ends it.
  @objc private func toggleScene() { player.isaScenes.star() }
  /// The scenes show on the seek bar when that was switched on in the list, and while the list is open.
  private var showsScenes: Bool { player.isaScenes.shownOnBar || panelItem == .scenes && isPanelOpen }

  /// The scenes of this film changed, here or in another window with the same film.
  func scenesChanged() {
    refresh()
    if hoverFraction != nil { updatePreview() }
    guard panelItem == .scenes, let panel, isPanelOpen else { return }
    if player.isaScenes.list == nil { closePanel() } else if !panel.isTyping { panel.reload() }
  }

  /// The scene whose page the panel shows, nil: all of them.
  private var editedScene: String?

  func showScenes(editing id: String? = nil) {
    guard player.isaScenes.list != nil else { player.isaScenes.perform(.list); return }
    editedScene = id
    open("Favorite scenes", sceneSections(), from: .scenes) { [weak self] in self?.sceneSections() ?? [] }
  }

  private func sceneSections() -> [ISAMenuPanel.Section] {
    guard let list = player.isaScenes.list else { return [] }
    if let id = editedScene, let s = list.scene(id) { return scenePage(list, s) }
    editedScene = nil
    let marks = player.isaScenes, now = marks.now, M = ISASceneMarks.self
    var sections: [ISAMenuPanel.Section] = []
    if let found = list.suggestion {
      let n = found.scenes.count
      sections.append(.init(title: "Is this the same film?", items: [
        .init(title: n == 1 ? "Yes, use its scene" : "Yes, use its \(n) scenes", detail: "Saved for “\(found.file.name)”", symbol: "questionmark.circle", staysOpen: true) { list.acceptSuggestion() },
        .init(title: "No, it's another film", symbol: "xmark", staysOpen: true) { list.declineSuggestion() },
      ]))
    }
    if let a = list.openStart {
      sections.append(.init(title: "Not finished", items: [
        .init(title: "End the scene here", detail: "It started at \(M.time(a))", symbol: "star.fill", staysOpen: true, value: ISASceneAction.end.shownKey) { marks.perform(.end) },
        .init(title: "Go to its start", symbol: "arrow.uturn.backward") { marks.jump(to: a) },
        .init(title: "Discard it", symbol: "xmark", staysOpen: true) { list.cancelStart() },
      ]))
    }
    if list.scenes.isEmpty {
      sections.append(.init(items: [.init(title: "No scenes yet", detail: M.howTo, symbol: "star", staysOpen: true)]))
    } else {
      sections.append(.init(title: list.scenes.count == 1 ? "1 scene" : "\(list.scenes.count) scenes", items: list.scenes.map { s in
        .init(title: list.title(of: s), detail: "\(M.range(s)) · \(M.length(s))", checked: s.start <= now && now < s.end, symbol: "play.fill",
              button: ("pencil", "Edit", { [weak self] in self?.editedScene = s.id; self?.panel?.startsAtTop = true })) { marks.go(to: s) }
      }))
    }
    var more: [ISAMenuPanel.Item] = [
      .init(title: "Show on the seek bar", detail: "Until this film is closed", checked: marks.shownOnBar, symbol: "eye", staysOpen: true) { marks.shownOnBar.toggle() },
    ]
    if let d = list.deleted.last {
      more.append(.init(title: "Undo delete", detail: "\(d.title.isEmpty ? "Scene" : d.title) · \(M.range(d))", symbol: "arrow.uturn.backward", staysOpen: true) { list.undoDelete() })
    }
    if list.openStart == nil { more.append(.init(title: ISASceneAction.start.name + " here", symbol: "star", staysOpen: true, value: ISASceneAction.start.shownKey) { marks.perform(.start) }) }
    more.append(.init(title: ISASceneAction.quick.name, symbol: "gobackward.60", staysOpen: true, value: ISASceneAction.quick.shownKey) { marks.perform(.quick) })
    // Only once there is a file: it is written with the first mark.
    let file = ISASceneStore.file(ISASceneStore.shared.folder, list.video.key)
    if FileManager.default.fileExists(atPath: file.path) {
      more.append(.init(title: "Show in Finder", detail: "Saved on this Mac, one small file per film", symbol: "folder") { NSWorkspace.shared.activateFileViewerSelecting([file]) })
    }
    sections.append(.init(items: more))
    return sections
  }

  /// One scene: name, start, end.
  private func scenePage(_ list: ISASceneList, _ s: ISAScene) -> [ISAMenuPanel.Section] {
    let marks = player.isaScenes, id = s.id
    func fine(_ t: Double) -> String { VideoTime(t).stringRepresentationWithPrecision(1) }
    return [
      .init(items: [.init(title: "All scenes", symbol: "chevron.left", staysOpen: true) { [weak self] in self?.editedScene = nil; self?.panel?.startsAtTop = true }]),
      .init(items: [
        .init(title: "Name", symbol: "character.cursor.ibeam", field: (s.title, list.title(of: s), { list.rename(id, $0) })),
        .init(title: "Start", symbol: "arrow.right.to.line", value: fine(s.start),
              stepper: ({ list.setStart(id, s.start - 1) }, { list.setStart(id, s.start + 1) })),
        .init(title: "End", symbol: "arrow.left.to.line", value: fine(s.end),
              stepper: ({ list.setEnd(id, s.end - 1) }, { list.setEnd(id, s.end + 1) })),
        .init(title: "Start it where the film is now", symbol: "mappin", staysOpen: true) { list.setStart(id, marks.now) },
        .init(title: "End it where the film is now", symbol: "mappin", staysOpen: true) { list.setEnd(id, marks.now) },
      ]),
      .init(items: [
        .init(title: "Play from its start", symbol: "play.fill", staysOpen: true) { marks.go(to: s) },
        .init(title: "Delete", detail: "It can be undone in the list", symbol: "trash", staysOpen: true) { [weak self] in self?.editedScene = nil; list.delete(id) },
      ]),
    ]
  }

  /// A right click on the seek bar: marks at that spot, whatever is playing.
  private func showSceneMenu(at f: Double, windowPoint p: NSPoint) {
    guard let duration = player.info.videoDuration?.second, duration > 0, let list = player.isaScenes.list else { return player.isaScenes.perform(.list) }
    let t = duration * f, marks = player.isaScenes
    var here: [ISAMenuPanel.Item] = [
      .init(title: list.openStart == nil ? "Start scene here" : "Start scene here instead", symbol: "star") { marks.start(at: t) },
      .init(title: "End scene here", detail: list.openStart.map { "It started at \(ISASceneMarks.time($0))" }, symbol: "star.fill") { marks.end(at: t) },
    ]
    if list.openStart != nil { here.swapAt(0, 1) }
    var sections = [ISAMenuPanel.Section(items: here)]
    if let s = scene(at: f, duration: duration) {
      sections.append(.init(title: list.title(of: s), items: [
        .init(title: "Play this scene", symbol: "play.fill") { marks.go(to: s) },
        .init(title: "Rename or change…", symbol: "pencil") { [weak self] in DispatchQueue.main.async { self?.showScenes(editing: s.id) } },
      ]))
    }
    sections.append(.init(items: [.init(title: "All scenes…", symbol: "list.star", value: ISASceneAction.list.shownKey) { [weak self] in DispatchQueue.main.async { self?.showScenes() } }]))
    open(ISASceneMarks.time(t), sections, from: .scenes, at: convert(p, from: nil))
  }

  /// The scene under a spot of the seek bar, with a few points to spare for a short one.
  private func scene(at f: Double, duration: Double) -> ISAScene? {
    player.isaScenes.list?.scene(at: duration * f, slack: 4 / Double(max(1, seekBar.band.width)) * duration)
  }

  private func sceneKeySection() -> ISAMenuPanel.Section {
    var items = ISASceneAction.allCases.map { a in
      ISAMenuPanel.Item(title: a.name, detail: a.isTaken ? "Your key bindings use \(ISAZoomKeys.display(a.key)) for something else" : nil, symbol: "keyboard",
                        value: a.shownKey ?? "None", recordKey: { a.setKey($0) })
    }
    if ISASceneAction.hasOwnKeys {
      items.append(.init(title: "Scene keys back to standard", symbol: "arrow.counterclockwise", staysOpen: true) { ISASceneAction.resetKeys() })
    }
    return .init(title: "Favorite scenes: click, then press a key", items: items)
  }

  @objc private func showSpeedPanel() {
    let current = player.mpv.getDouble(MPVOption.PlaybackControl.speed)
    let items: [ISAMenuPanel.Item] = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0].map { speed in
      .init(title: speed == 1 ? "Normal" : ISAControlBar.speedText(speed),
            checked: abs(current - speed) < 0.01) { [weak self] in self?.player.setSpeed(speed) }
    }
    open("Playback speed", [.init(items: items)], from: .speed)
  }

  @objc private func showSettingsPanel() {
    open("Settings", settingsSections(), from: .settings) { [weak self] in self?.settingsSections() ?? [] }
  }

  private func settingsSections() -> [ISAMenuPanel.Section] {
    let p = player, w = mainWindow
    func seconds(_ v: Double) -> String { abs(v) < 0.05 ? "0 s" : String(format: "%+.1f s", v) }
    let subScale = p.isaUserSubScale
    let subDelay = p.mpv.getDouble(MPVOption.Subtitles.subDelay)
    let audioDelay = p.mpv.getDouble(MPVOption.Audio.audioDelay)
    let auto = Preference.bool(for: .isaAutoRemoveBlackBars)
    var picture: [ISAMenuPanel.Item] = [
      .init(title: "Fill screen", detail: "B", checked: p.isBlackBarRemovalOn, symbol: "rectangle.expand.vertical",
            staysOpen: true) { p.toggleBlackBars() },
      .init(title: "Fill screen automatically", checked: auto, symbol: "wand.and.stars", staysOpen: true) {
        Preference.set(!auto, for: .isaAutoRemoveBlackBars)
        if !auto, !p.isBlackBarRemovalOn, p.info.state.active { p.setBlackBarRemoval(true) }
      },
      .init(title: "Zoom", symbol: "plus.magnifyingglass",
            value: ISAControlBar.zoomText(p.isaZoomGoal, fill: p.isaFillZoom),
            slider: .init(value: p.isaZoomGoal, range: 1...PlayerCore.isaMaxZoom,
                          text: { ISAControlBar.zoomText($0, fill: p.isaFillZoom) },
                          changed: { p.isaSetZoom($0) })),
      .init(title: "Zoom in key", detail: "Click, then press a key", symbol: "keyboard",
            value: ISAZoomKeys.display(ISAZoomKeys.zoomIn), recordKey: { key in
              if key == ISAZoomKeys.zoomOut { ISAZoomKeys.zoomOut = ISAZoomKeys.zoomIn }
              ISAZoomKeys.zoomIn = key
            }),
      .init(title: "Zoom out key", detail: "Click, then press a key", symbol: "keyboard",
            value: ISAZoomKeys.display(ISAZoomKeys.zoomOut), recordKey: { key in
              if key == ISAZoomKeys.zoomIn { ISAZoomKeys.zoomIn = ISAZoomKeys.zoomOut }
              ISAZoomKeys.zoomOut = key
            }),
    ]
    let subtitles: [ISAMenuPanel.Item] = [
      .init(title: "Size", symbol: "textformat.size", value: "\(Int((subScale * 100).rounded()))%",
            stepper: ({ p.setSubScale(max(0.3, subScale - 0.1)) }, { p.setSubScale(min(3, subScale + 0.1)) })),
      .init(title: "Timing", detail: "− shows them earlier", symbol: "clock", value: seconds(subDelay),
            stepper: ({ p.setSubDelay(subDelay - 0.1) }, { p.setSubDelay(subDelay + 0.1) })),
    ]
    let audio: [ISAMenuPanel.Item] = [
      .init(title: "Timing", detail: "− plays the sound earlier", symbol: "clock", value: seconds(audioDelay),
            stepper: ({ p.setAudioDelay(audioDelay - 0.1) }, { p.setAudioDelay(audioDelay + 0.1) })),
    ]
    if ISAZoomKeys.zoomIn != ISAZoomKeys.defaultIn || ISAZoomKeys.zoomOut != ISAZoomKeys.defaultOut {
      picture.append(.init(title: "Zoom keys back to + and −", symbol: "arrow.counterclockwise", staysOpen: true) {
        ISAZoomKeys.zoomIn = ISAZoomKeys.defaultIn; ISAZoomKeys.zoomOut = ISAZoomKeys.defaultOut
      })
    }
    var resets: [ISAMenuPanel.Item] = []
    if abs(subDelay) > 0.01 || abs(audioDelay) > 0.01 || abs(subScale - 1) > 0.01 {
      resets.append(.init(title: "Reset size and timing", symbol: "arrow.counterclockwise", staysOpen: true) {
        p.setSubScale(1); p.setSubDelay(0); p.setAudioDelay(0)
      })
    }
    let window: [ISAMenuPanel.Item] = [
      .init(title: "Keep window on top", checked: w.isOntop, symbol: "pin", staysOpen: true) {
        w.setWindowFloatingOnTop(!w.isOntop)
      },
      .init(title: "Picture in picture", symbol: "pip.enter") { w.enterPIP() },
      .init(title: "Take a screenshot", symbol: "camera") { _ = p.screenshot() },
      .init(title: "All settings…", symbol: "slider.horizontal.3") { w.sidebars.show(sidebar: .settings) },
    ]
    let layouts = ISABarLayout.allCases, at = layouts.firstIndex(of: ISABarDesign.layout) ?? 0
    let accents = ISABarPalette.presets
    let accentAt = accents.firstIndex { $0.id == ISABarDesign.current.accent }
    func accent(_ step: Int) {
      let i = ((accentAt ?? 0) + (accentAt == nil ? 0 : step) + accents.count) % accents.count
      ISABarDesign.edit { $0.accent = accents[i].id }
    }
    let barSize = ISABarDesign.current.size
    func size(_ step: Double) {
      let r = ISABarStyle.sizeRange
      ISABarDesign.edit { $0.size = min(r.upperBound, max(r.lowerBound, (($0.size + step) * 20).rounded() / 20)) }
    }
    let barItems: [ISAMenuPanel.Item] = [
      .init(title: "Layout", symbol: "rectangle.bottomthird.inset.filled", value: ISABarDesign.layout.name,
            stepper: ({ ISABarDesign.layout = layouts[(at + layouts.count - 1) % layouts.count] },
                      { ISABarDesign.layout = layouts[(at + 1) % layouts.count] })),
      .init(title: "Colour", symbol: "paintpalette", value: accentAt.map { accents[$0].name } ?? "Custom",
            stepper: ({ accent(-1) }, { accent(1) })),
      .init(title: "Size", symbol: "arrow.up.left.and.arrow.down.right", value: "\(Int((barSize * 100).rounded()))%",
            stepper: ({ size(-0.05) }, { size(0.05) })),
      .init(title: "Customise the playback bar…", symbol: "slider.horizontal.below.rectangle") { SettingsPageBar.open() },
    ]
    let C = ISACenterControls.self
    let skipIndex = C.skipChoices.firstIndex(of: C.skipSeconds) ?? 2
    let sizeIndex = C.sizeChoices.firstIndex { $0.value == C.sizeFactor } ?? 1
    let backdrop = C.backdrop
    func changed() { for b in PlayerCore.playerCores.compactMap({ $0.mainWindow?.isaControlBar }) { b.skipSettingsChanged() } }
    var centre: [ISAMenuPanel.Item] = [
      .init(title: "Show centre buttons", detail: "Back, play / pause, forward", checked: C.enabled,
            symbol: "play.circle", staysOpen: true) { C.enabled.toggle(); changed() },
      .init(title: "Skip", detail: "Also the bar's skip buttons", symbol: "goforward", value: "\(Int(C.skipSeconds)) s",
            stepper: ({ C.skipSeconds = C.skipChoices[max(0, skipIndex - 1)]; changed() },
                      { C.skipSeconds = C.skipChoices[min(C.skipChoices.count - 1, skipIndex + 1)]; changed() })),
    ]
    if C.enabled {
      centre += [
        .init(title: "Size", symbol: "circle.circle", value: C.sizeChoices[sizeIndex].name,
              stepper: ({ C.sizeFactor = C.sizeChoices[max(0, sizeIndex - 1)].value; changed() },
                        { C.sizeFactor = C.sizeChoices[min(C.sizeChoices.count - 1, sizeIndex + 1)].value; changed() })),
        .init(title: "Background", detail: "0% shows only the icons", symbol: "circle.lefthalf.filled",
              value: "\(Int((backdrop * 100).rounded()))%",
              stepper: ({ C.backdrop = max(0, backdrop - 0.05); changed() }, { C.backdrop = min(0.6, backdrop + 0.05); changed() })),
      ]
    }
    // First, so another theme is two clicks away: a right click anywhere on the bar, then its name.
    let themes: [ISACharacter?] = [nil, .gr, .dd], theme = ISATheme.character
    var themeItems: [ISAMenuPanel.Item] = themes.map { c in
      .init(title: c?.name ?? "No theme", checked: c == theme, symbol: c == nil ? "circle.slash" : c == .gr ? "flame" : "shield.lefthalf.filled", staysOpen: true) { ISATheme.character = c }
    }
    themeItems.append(.init(title: "Customise themes…", symbol: "paintbrush") { SettingsPageTheme.open() })
    return [.init(title: "Theme", items: themeItems), .init(title: "Picture", items: picture), .init(title: "Playback bar", items: barItems), .init(title: "Centre buttons", items: centre),
            .init(title: "Subtitles", items: subtitles),
            .init(title: "Audio", items: audio + resets), sceneKeySection(), .init(title: "More", items: window)]
  }

  /// "Normal", "Fill screen" or a percentage of the normal picture.
  static func zoomText(_ z: Double, fill: Double) -> String {
    if fill > 1.0001, abs(log(z) - log(fill)) < 0.012 { return "Fill screen" }
    if z <= 1.0005 { return "Normal" }
    return "\(Int((z * 100).rounded()))%"
  }

  static func speedText(_ speed: Double) -> String {
    (String(format: "%.2f", speed).replacingOccurrences(of: #"\.?0+$"#, with: "", options: .regularExpression)) + "×"
  }

  // MARK: State

  /// Bring every control up to date with the player. Cheap; called from the UI sync timer.
  func refresh() {
    let info = player.info
    let duration = info.videoDuration?.second ?? 0
    let position = info.videoPosition?.second ?? 0
    if let pending = pendingSeek, duration > 0,
       abs(position / duration - pending.fraction) * duration < pending.near || CACurrentMediaTime() - pending.at > pending.limit {
      pendingSeek = nil
    }
    let paused = info.state == .paused || !info.state.active
    center?.update(paused: paused, active: info.state.active)
    if isPanelOpen, panelItem == .settings { panel?.setSliderValue(player.isaZoomGoal) }
    filmInfo.update()

    var s = face.state
    s.paused = paused
    // Until the player reaches a spot that was just clicked, the knob stays there instead of
    // jumping back to the old position for a moment.
    s.position = pendingSeek?.fraction ?? (duration > 0 ? min(1, max(0, position / duration)) : 0)
    s.buffered = duration > 0 && info.cacheTime > 0 ? min(1, Double(info.cacheTime) / duration) : 0
    s.chapters = duration > 0 ? info.chapters.map { $0.time.second / duration } : []
    let scenes = player.isaScenes.list
    let shown = showsScenes ? scenes?.scenes ?? [] : player.isaScenes.justSaved.flatMap { scenes?.scene($0.id) }.map { [$0] } ?? []
    s.scenes = duration > 0 ? shown.map { min(1, $0.start / duration)...min(1, max($0.start, $0.end) / duration) } : []
    s.marking = scenes?.openStart != nil
    s.openScene = duration > 0 ? scenes?.openStart.map { min(1, $0 / duration) } : nil
    s.volume = min(1, info.volume / maxVolume)
    s.muted = info.isMuted || info.volume == 0
    s.hasAudio = info.aid != 0
    s.audioName = info.audioTracks.first { $0.id == info.aid }.map(shortName) ?? "None"
    s.subtitlesOn = info.sid != 0
    s.subtitleName = info.subTracks.first { $0.id == info.sid }.map(shortName) ?? "Off"
    s.speed = ISAControlBar.speedText(info.playSpeed)
    s.filled = info.isaBlackBars.enabled
    // The user's own zoom shows as a number on the button (e.g. 1.5×).
    s.zoom = info.isaBlackBars.fill.customZoom.map { String(format: "%.1f×", $0) }
    s.fullScreen = mainWindow.fsState.isFullscreen
    s.pip = mainWindow.pipStatus == .inPIP
    let playlist = info.playlist
    s.hasNext = playlist.firstIndex { $0.isPlaying }.map { $0 + 1 < playlist.count } ?? false
    s.title = filmInfo.names.title
    s.subtitle = filmInfo.names.line
    s.badges = filmInfo.badges
    s.endsAt = filmInfo.endsAt(left: duration - position, speed: info.playSpeed)
    s.skip = Int(ISACenterControls.skipSeconds)
    setTimes(&s)
    face.show(s)
    // An open panel keeps its button lit.
    if let item = panelItem, item != .scenes, isPanelOpen { button(item).isOn = true }
    assistantButton.isOn = isAssistantOpen
    placeSubtitles()
  }

  /// Keep the subtitles clear of the bar while it shows.
  func placeSubtitles() {
    let shows = mainWindow.animationState == .shown || mainWindow.animationState == .willShow
    guard shows, ISABarDesign.current.liftSubtitles, !isHiddenOrHasHiddenAncestor, window != nil, mainWindow.loaded else {
      player.isaLiftSubtitles(above: nil)
      return
    }
    let video = mainWindow.videoView
    let y = video.convert(NSPoint(x: 0, y: face.subtitleFloor), from: face).y
    player.isaLiftSubtitles(above: Double(video.isFlipped ? video.bounds.height - y : y))
  }

  private func updateTimes() {
    var s = face.state
    setTimes(&s)
    face.show(s)
  }

  private func setTimes(_ s: inout ISABarFace.State) {
    let info = player.info
    guard let duration = info.videoDuration else { return }
    var position = info.videoPosition ?? .zero
    if seekBar.isDragging, let f = hoverFraction { position = VideoTime(duration.second * f) }
    else if let pending = pendingSeek { position = VideoTime(duration.second * pending.fraction) }
    s.elapsed = position.stringRepresentation
    let left = VideoTime(max(0, duration.second - position.second))
    s.remaining = showRemaining ? "-" + left.stringRepresentation : duration.stringRepresentation
  }

  // MARK: Layout

  override func layout() {
    super.layout()
    scale = ISAControlBar.scale(forWidth: bounds.width)
    if hoverFraction != nil { updatePreview() }
    if let p = assistantPanel, let host = superview {
      p.place()
      center?.rightInset = host.bounds.width - p.frame.minX
    }
  }

  // MARK: Assistant (Isa)

  private(set) var assistantPanel: ISAAssistantPanel?
  var isAssistantOpen: Bool { assistantPanel != nil }

  @objc func toggleAssistant() {
    if assistantPanel != nil { closeAssistant() } else { openAssistant() }
  }

  func openAssistant() {
    guard assistantPanel == nil, let host = superview else { return }
    closePanel(animated: false)
    hidePreview()
    let p = ISAAssistantPanel(bar: self)
    assistantPanel = p
    assistantButton.isOn = true
    p.show(in: host)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { ISAVoiceEngine.warmVoices() }
    center?.rightInset = host.bounds.width - p.frame.minX
    // Keep the bar up (and the pointer) while the panel is open.
    isHidden = false
    if alphaValue < 1 { animator().alphaValue = 1 }
    mainWindow.fadeableViews.update()
  }

  /// The sparkle button's centre in `view`'s coordinates (where Isa's panel opens from).
  func assistantButtonCenter(in view: NSView) -> NSPoint? {
    guard !assistantButton.isHidden, assistantButton.window != nil else { return nil }
    return view.convert(NSPoint(x: assistantButton.bounds.midX, y: assistantButton.bounds.midY), from: assistantButton)
  }

  func closeAssistant() {
    assistantPanel?.close()
    assistantPanel = nil
    assistantButton.isOn = false
    center?.rightInset = 0
    // Normal auto-hide again, starting from now.
    mainWindow.fadeableViews.update()
    if mainWindow.animationState == .shown || mainWindow.animationState == .willShow { mainWindow.updateTimer() }
    else { mainWindow.hideUI() }   // everything else already faded: let the bar follow
  }

  /// `script-message isa-assistant open|close|toggle|settings|chat|ask <text>|chip <n>|clear|stop|
  /// dump <file>|frame <file>|context <file>|title <text>|selftest <file>`
  func handleAssistantMessage(_ args: [String]) {
    let player = mainWindow.player
    switch args.first ?? "" {
    case "open": mainWindow.showUI(); openAssistant()
    case "close": closeAssistant()
    case "toggle": mainWindow.showUI(); toggleAssistant()
    case "settings": openAssistant(); assistantPanel?.showSettings(true)
    case "chat": openAssistant(); assistantPanel?.showSettings(false)
    case "ask" where args.count > 1:
      openAssistant()
      assistantPanel?.showSettings(false)
      player.isaAssistant.ask(args.dropFirst().joined(separator: " "), attachFrame: false)
    case "askframe" where args.count > 1:
      openAssistant()
      assistantPanel?.showSettings(false)
      player.isaAssistant.ask(args.dropFirst().joined(separator: " "), attachFrame: true)
    case "chip" where args.count > 1:
      if let i = Int(args[1]), ISAAssistant.chips.indices.contains(i) {
        openAssistant()
        assistantPanel?.showSettings(false)
        player.isaAssistant.ask(ISAAssistant.chips[i], attachFrame: i <= 1)
      }
    case "clear": player.isaAssistant.clear()
    case "uistate" where args.count > 1:
      // Test: is the bar up while Isa is open, and does it fade again after?
      let c = center
      let text = "panel=\(isAssistantOpen) sparkleOn=\(assistantButton.isOn) bar.hidden=\(isHidden) bar.alpha=\(alphaValue) "
        + "center.hidden=\(c?.isHidden ?? true) center.alpha=\(c?.alphaValue ?? 0) state=\(mainWindow.animationState) fs=\(mainWindow.fsState.isFullscreen)\n"
      try? text.write(toFile: args[1], atomically: true, encoding: .utf8)
    case "titles" where args.count > 1:
      // Test: every visible title must name the file now playing.
      let text = "window=\(mainWindow.window?.title ?? "")\nbar=\(face.state.title)\nbarline=\(face.state.subtitle)\n"
        + "isa=\(assistantPanel?.watchingTitle ?? "")\nfile=\(player.info.currentURL?.lastPathComponent ?? "")\n"
      try? text.write(toFile: args[1], atomically: true, encoding: .utf8)
    case "openwith" where args.count > 1:
      // Test: the path Finder's "Open With" takes (AppDelegate → PlayerCore.openURLs).
      _ = PlayerCore.openURLs([URL(fileURLWithPath: args.dropFirst().joined(separator: " "))])
    case "closewindow": mainWindow.window?.close()   // test: the panel must not come back
    case "stop": player.isaAssistant.stop()
    case "type" where args.count > 1: assistantPanel?.input.stringValue = args.dropFirst().joined(separator: " ")
    case "dump" where args.count > 1:
      player.isaAssistant.dump(to: args[1], panelOpen: isAssistantOpen)
      if let text = assistantPanel?.renderedChatText { try? text.write(toFile: args[1] + ".chat.txt", atomically: true, encoding: .utf8) }
    case "frame" where args.count > 1: player.isaAssistant.saveFrame(to: args[1])
    case "context" where args.count > 1: player.isaAssistant.saveContext(to: args[1])
    case "title" where args.count > 1: player.isaAssistant.setTitle(args.dropFirst().joined(separator: " "))
    case "selftest" where args.count > 1: ISAAssistantSelfTest.run(to: args[1])
    case "orb":
      // Pin the orb's state for screenshots: orb idle|listening|thinking|answering|error|auto [level].
      let states: [String: ISAAssistantOrb.State] = ["idle": .idle, "listening": .listening, "thinking": .thinking,
                                                     "answering": .answering, "error": .error]
      assistantPanel?.forcedOrbState = args.count > 1 ? states[args[1]] : nil
      if args.count > 2, let level = Float(args[2]) {
        assistantPanel?.bigOrb.setLevel(level); assistantPanel?.headerOrb.setLevel(level)
      }
    case "listen": openAssistant(); assistantPanel?.startListening(hold: args.count > 1 && args[1] == "hold")
    case "listenstop": assistantPanel?.finishListening(send: args.count > 1 && args[1] == "send")
    case "sources" where args.count > 1:
      if let i = Int(args[1]), player.isaAssistant.messages.indices.contains(i) {
        assistantPanel?.toggleSources(player.isaAssistant.messages[i])
      }
    case "deeper" where args.count > 1:
      if let i = Int(args[1]), player.isaAssistant.messages.indices.contains(i) {
        player.isaAssistant.askDeeper(player.isaAssistant.messages[i])
      }
    case "speak" where args.count > 1:
      // Voice-output check: read a sentence with the chosen voice.
      let sp = assistantPanel?.speaker ?? ISAAssistantSpeaker()
      sp.feed(args.dropFirst().joined(separator: " ")); sp.finish()
    case "transcribe" where args.count > 2: ISAVoiceSelfTest.transcribe(args[1], to: args[2])
    case "typetest" where args.count > 2:
      // Types text with real key events through AppKit's own order (window key equivalents, the
      // menus, then the first responder), as if pressed on the keyboard: typetest <field> <out> <text…>
      // field = input | key (the settings API key field) | video (keys to the picture).
      ISAKeyTest.run(bar: self, field: args[1], out: args[2], text: args.dropFirst(3).joined(separator: " "))
    case "voiceerror" where args.count > 1:
      let errors: [String: ISAVoiceError] = ["mic": .micDenied, "speech": .speechDenied, "noaudio": .noAudio, "nothing": .nothingHeard]
      if let e = errors[args[1]] { openAssistant(); assistantPanel?.showVoiceErrorForTest(e) }
    case "voicefile" where args.count > 1:
      // The panel's own voice flow (mic button), with a recording in place of the microphone.
      ISAAssistantListener.testFile = args[1]
      ISAAssistantListener.debugResults = true
      openAssistant(); assistantPanel?.startListening()
    case "mictest" where args.count > 2:
      // Listens through the real microphone for <seconds>, writes level/buffers/transcript length.
      ISAKeyTest.micTest(seconds: Double(args[1]) ?? 6, out: args[2])
    case "openprobe" where args.count > 1:
      // Opens the panel and samples how it looks every 50 ms for 1 s (opacity, mask, orb scale, bar).
      mainWindow.showUI()
      if assistantPanel != nil { closeAssistant() }
      let t0 = CACurrentMediaTime()
      openAssistant()
      var lines: [String] = []
      for i in 0...20 {
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.05) { [weak self] in
          let state = self?.assistantPanel?.settledState ?? "no panel"
          lines.append(String(format: "%4.0fms %@", (CACurrentMediaTime() - t0) * 1000, state))
          if i == 20 { try? (lines.joined(separator: "\n") + "\n").write(toFile: args[1], atomically: true, encoding: .utf8) }
        }
      }
    case "orbstats" where args.count > 1:
      let orbs = [assistantPanel?.bigOrb, assistantPanel?.headerOrb].compactMap { $0 }
      let text = orbs.map { String(format: "visible=%d frames=%d gpu=%.3fms ", $0.isHiddenOrHasHiddenAncestor ? 0 : 1, $0.framesDrawn, $0.gpuMilliseconds) + $0.debugGeometry }
      try? (text.joined(separator: "\n") + "\n").write(toFile: args[1], atomically: true, encoding: .utf8)
    case "history":
      // history [search text…]: opens Isa's history page (and types a search).
      openAssistant(); assistantPanel?.showHistory(true)
      if args.count > 1, let h = assistantPanel?.historyView {
        h.searchField.stringValue = args.dropFirst().joined(separator: " "); h.reloadList()
      }
    case "historyopen" where args.count > 1:
      if let h = assistantPanel?.historyView, let i = Int(args[1]) {
        let list = ISAAssistantHistory.shared.search(h.searchField.stringValue)
        if list.indices.contains(i) { h.open(list[i]) }
      }
    case "historyback": assistantPanel?.historyView.closeChat()
    case "settingsvoice": assistantPanel?.settings.scrollToVoice()
    case "header" where args.count > 1:
      try? ((assistantPanel?.headerState ?? "") + "\n").write(toFile: args[1], atomically: true, encoding: .utf8)
    case "click" where args.count > 1: assistantPanel?.clickHeader(args[1])
    case "wheel" where args.count > 1: if let d = Double(args[1]) { assistantPanel?.wheel(CGFloat(d)) }
    case "scrollstate" where args.count > 1:
      if let st = assistantPanel?.chatScrollState {
        try? "\(st.offset) \(st.max) \(st.following)\n".write(toFile: args[1], atomically: true, encoding: .utf8)
      }
    case "historydump" where args.count > 1:
      // Rows shown, the empty line, the open chat's text and whether it can be continued.
      ISAAssistantHistory.shared.flush()
      let h = assistantPanel?.historyView
      var lines = ["saved=\(ISAAssistantHistory.shared.chats.count)", "empty=\(h?.emptyText ?? "")",
                   "open=\(h?.openChat?.title ?? "")", "canContinue=\(h?.canContinue ?? false)"]
      lines += (h?.visibleRowTitles ?? []).map { "row=" + $0 }
      lines.append("detail=" + (h?.detailText ?? "").replacingOccurrences(of: "\n", with: " / "))
      lines.append("frames=" + (h?.debugFrames ?? ""))
      try? (lines.joined(separator: "\n") + "\n").write(toFile: args[1], atomically: true, encoding: .utf8)
    case "historydelete" where args.count > 1:
      if let i = Int(args[1]), ISAAssistantHistory.shared.chats.indices.contains(i) {
        ISAAssistantHistory.shared.delete(ISAAssistantHistory.shared.chats[i].id)
      }
    case "historyclear": ISAAssistantHistory.shared.clearAll()
    case "continue":
      if let c = assistantPanel?.historyView.openChat { player.isaAssistant.continueChat(c); assistantPanel?.showHistory(false) }
    case "previewvoice" where args.count > 2:
      if let e = ISAVoiceEngine(rawValue: args[1]) { openAssistant(); assistantPanel?.speaker.preview(engine: e, voice: args[2]) }
    case "speakstats" where args.count > 1:
      let sp = assistantPanel?.speaker
      let delays = (sp?.firstAudioDelays ?? []).map { String(format: "%.0f", $0 * 1000) }.joined(separator: ",")
      let text = "speaking=\(sp?.isSpeaking ?? false) engine=\(sp?.lastEngineUsed?.rawValue ?? "-") firstAudioMs=\(delays) error=\(sp?.lastError ?? "-") volume=\(player.mpv.getDouble(MPVOption.Audio.volume))\n"
      try? text.write(toFile: args[1], atomically: true, encoding: .utf8)
    case "speakstop": assistantPanel?.speaker.stop()
    case "voices" where args.count > 1:
      let text = ISAVoiceEngine.macVoices.prefix(10).map { "\($0.name) \($0.language) \(ISAVoiceEngine.qualityName($0.quality))" }.joined(separator: "\n")
      try? (text + "\n").write(toFile: args[1], atomically: true, encoding: .utf8)
    case "models":
      // Test hook: press "Refresh list"; "models <file>" writes the status line and the cached list.
      openAssistant(); assistantPanel?.showSettings(true)
      if args.count > 1, let settings = assistantPanel?.settings {
        let p = ISAAssistantSettings.provider
        let text = settings.modelStatusText + "\n" + ISAAssistantSettings.cachedModels(for: p).joined(separator: "\n")
        try? text.write(toFile: args[1], atomically: true, encoding: .utf8)
      } else {
        assistantPanel?.settings.refreshModels()
      }
    default: break
    }
  }

  // MARK: Preview

  /// For testing over mpv's IPC (a script can't move the mouse):
  /// `script-message isa-ui show` shows the controls, `isa-ui hover 0.4` also points at 40 %.
  func handleMessage(_ args: [String]) {
    if args.first == "winid", args.count > 1 {
      // The window's number, for `screencapture -l` (works for a window on another Space too).
      try? "\(mainWindow.window?.windowNumber ?? 0)".write(toFile: args[1], atomically: true, encoding: .utf8)
      return
    }
    if args.first == "winsize", args.count > 2, let w = Double(args[1]), let h = Double(args[2]), let win = mainWindow.window {
      // Tests: resize the window (points), keeping its top-left corner.
      var f = win.frame
      f.origin.y += f.height - h
      f.size = NSSize(width: w, height: h)
      win.setFrame(f, display: true)
      return
    }
    if args.first == "uitext", args.count > 1 {
      // Tests: write every text a user can read in the menus, both Settings windows, About and
      // the welcome window to a file (one "where<TAB>text" line each).
      ISAUIText.dump(to: args[1])
      return
    }
    if args.first == "toexternal", let win = mainWindow.window,
       let screen = NSScreen.screens.first(where: { $0.frame.origin != .zero }) {
      // Tests: move the window onto the external display (top-left), like tobuiltin.
      let v = screen.visibleFrame
      win.setFrameTopLeftPoint(NSPoint(x: v.minX + 40, y: v.maxY - 40))
      return
    }
    if args.first == "tobuiltin", let win = mainWindow.window,
       let screen = NSScreen.screens.first(where: { $0.frame.origin == .zero }) {
      // Tests: move the window onto the built-in (main) screen, top-left, so it is on screen even
      // when another display shows a full-screen space.
      let v = screen.visibleFrame
      win.setFrameTopLeftPoint(NSPoint(x: v.minX + 20, y: v.maxY - 20))
      return
    }
    if args.first == "layerinfo", args.count > 1 {
      // Tests: the video layer's transform and hand-over state.
      let l = mainWindow.videoView.videoLayer, t = l.transform
      try? "scale \(t.m11) \(t.m22) move \(t.m41) \(t.m42) pending \(l.isaHandoverPending) timer \(player.info.isaBlackBars.fill.timer != nil) zoom \(player.info.isaBlackBars.fill.mpvGeometry.zoom)"
        .write(toFile: args[1], atomically: true, encoding: .utf8)
      return
    }
    if handleDesignMessage(args) { return }
    if args.first == "bars" { player.toggleBlackBars(); return }
    if args.first == "zoominfo", args.count > 1 {
      // Tests: the zoom now, where it is going, the fill size, the button and mpv's own values.
      let f = player.info.isaBlackBars.fill
      let line = String(format: "now %.4f goal %.4f fill %.4f custom %@ filled %@ moving %@ button %@ vzoom %.4f subscale %.4f subpos %.3f",
                        player.isaZoomNow, player.isaZoomGoal, player.isaFillZoom, f.customZoom.map { String($0) } ?? "nil",
                        String(player.info.isaBlackBars.enabled), String(f.timer != nil), barsButton.text ?? "-",
                        player.mpv.getDouble(MPVOption.Video.videoZoom), player.mpv.getDouble(MPVOption.Subtitles.subScale),
                        player.mpv.getDouble(MPVOption.Subtitles.subPos))
      try? line.write(toFile: args[1], atomically: true, encoding: .utf8)
      return
    }
    if args.first == "zoomscroll", args.count > 2, let lines = Int32(args[1]) {
      // Tests: a real scroll event (wheel lines, or trackpad pixels with "precise") over the Fill
      // screen button, through the button's own scrollWheel.
      let precise = args[2] == "precise"
      guard let cg = CGEvent(scrollWheelEvent2Source: nil, units: precise ? .pixel : .line, wheelCount: 1,
                             wheel1: lines, wheel2: 0, wheel3: 0), let e = NSEvent(cgEvent: cg) else { return }
      barsButton.scrollWheel(with: e)
      return
    }
    if args.first == "zoomslider", args.count > 1, let v = Double(args[1]) {
      // Tests: drag the Settings panel's zoom slider to v (opens the panel).
      if !(isPanelOpen && panelItem == .settings) { showSettingsPanel() }
      DispatchQueue.main.async { [weak self] in
        guard let slider = self?.panel?.isaFind(NSSlider.self) else { return }
        slider.doubleValue = v
        slider.sendAction(slider.action, to: slider.target)
      }
      return
    }
    if args.first == "zoompress", args.count > 2, let code = UInt16(args[2]), let win = window {
      // Tests: a real key press through AppKit (menus, window, controller): zoompress <chars> <keyCode> [shift]
      let shift = args.count > 3 && args[3] == "shift"
      let chars = args[1] == "space" ? " " : args[1]
      if let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: shift ? [.shift] : [], timestamp: ProcessInfo.processInfo.systemUptime,
                                  windowNumber: win.windowNumber, context: nil, characters: chars,
                                  charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code) {
        NSApp.sendEvent(e)
      }
      return
    }
    if args.first == "zoomkeys", args.count > 2 {
      // Tests: set the zoom keys (mpv key names) as the Settings rows would.
      ISAZoomKeys.zoomIn = args[1]; ISAZoomKeys.zoomOut = args[2]
      return
    }
    // Test: the button's own click path (bar shown as a click would show it), without moving the mouse.
    if args.first == "clickbars" { mainWindow.showUI(); barsButton.sendAction(barsButton.action, to: barsButton.target); return }
    if args.first == "barsbutton", args.count > 1 {
      // Test: where the bars button is on screen (Quartz coordinates, top-left origin), to click it for real.
      // (the caller moves the mouse there first, which brings the bar up)
      guard let win = barsButton.window else { return }
      let r = win.convertToScreen(barsButton.convert(barsButton.bounds, to: nil))
      let top = NSScreen.screens.first?.frame.maxY ?? 0
      try? String(format: "%.0f %.0f\n", r.midX, top - r.midY).write(toFile: args[1], atomically: true, encoding: .utf8)
      return
    }
    if args.first == "probe", args.count > 1 {
      if args[1] == "off" { ViewLayer.isaProbeFlush(); ViewLayer.isaProbePath = nil } else { ViewLayer.isaProbePath = args[1] }
      return
    }
    if args.first == "subprobe", args.count > 1 {
      ViewLayer.isaSubProbe = nil
      if args[1] != "off" {
        FileManager.default.createFile(atPath: args[1], contents: nil)
        ViewLayer.isaSubProbe = FileHandle(forWritingAtPath: args[1])
      }
      return
    }
    if args.first == "occlusion", args.count > 1 {
      let visible = mainWindow.window?.occlusionState.contains(.visible) ?? false
      try? "visible=\(visible) async=\(mainWindow.videoView.videoLayer.isAsynchronous)".write(toFile: args[1], atomically: true, encoding: .utf8)
      return
    }
    if args.first == "panel", args.count > 1 {
      mainWindow.showUI()
      switch args[1] {
      case "audio": showAudioPanel()
      case "subs": showSubtitlePanel()
      case "speed": showSpeedPanel()
      case "settings": showSettingsPanel()
      case "scenes": showScenes()
      default: closePanel()
      }
      return
    }
    if args.first == "knobtrace", args.count > 2, let seconds = Double(args[2]) {
      // Log the knob's on-screen position every screen refresh for `seconds`.
      var lines: [String] = []
      let start = CACurrentMediaTime()
      let path = args[1]
      let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] t in
        guard let self else { t.invalidate(); return }
        let now = CACurrentMediaTime() - start
        lines.append(String(format: "%.4f %.4f", now, self.seekBar.presentedFraction()))
        if now > seconds { t.invalidate(); try? lines.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8) }
      }
      RunLoop.main.add(timer, forMode: .common)
      return
    }
    if args.first == "fullscreen" { mainWindow.toggleWindowFullScreen(); return }
    if args.first == "onlinesubs" { mainWindow.menuActionHandler.menuFindOnlineSub(.dummy); return }
    if args.first == "center", args.count > 1, let center {
      // Press a centre button as a click would: `isa-ui center back|play|forward`.
      mainWindow.showUI()
      let button = ["back": center.backButton, "play": center.playButton, "forward": center.forwardButton][args[1]]
      if let button { button.flash(); _ = button.sendAction(button.action, to: button.target) }
      return
    }
    mainWindow.showUI()
    if ["hover", "press", "release"].contains(args.first ?? ""), args.count > 1, let f = Double(args[1]) {
      hoverFraction = f
      seekBar.simulate(hover: f, pressed: args.first == "press")
      updatePreview()
    } else if args.first == "hide" {
      mainWindow.hideUI(force: true)
    }
  }

  /// Tests of the bar's look: `isa-ui barlayout pill|info|panel|capsules`, `barset <setting> <JSON value>`,
  /// `barreset`, `barframes <file>` (every part's frame), `bartip <button>` (shows its name tag), `baredit …` (the Settings page).
  private func handleDesignMessage(_ args: [String]) -> Bool {
    switch args.first ?? "" {
    case "barlayout" where args.count > 1: if let l = ISABarLayout(rawValue: args[1]) { ISABarDesign.layout = l }
    case "barreset": ISABarDesign.reset(ISABarDesign.layout)
    case "barset" where args.count > 2:
      let layout = ISABarDesign.layout
      guard let data = try? JSONEncoder().encode(ISABarDesign.current),
            var all = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
            let value = try? JSONSerialization.jsonObject(with: Data(args[2].utf8), options: .fragmentsAllowed) else { return true }
      all[args[1]] = value
      if let new = try? JSONSerialization.data(withJSONObject: all) { ISABarDesign.set(ISABarStyle(saved: new, for: layout), for: layout) }
    case "barframes" where args.count > 1: try? face.report().write(toFile: args[1], atomically: true, encoding: .utf8)
    case "bartip" where args.count > 1:
      mainWindow.showUI()
      face.allButtons.forEach { $0.simulateHover(false) }
      let b = ["play": face.playButton, "back": face.backButton, "forward": face.forwardButton, "mute": face.muteButton][args[1]]
        ?? ISABarItem(rawValue: args[1]).map { button($0) }
      b?.simulateHover(true)
    case "baredit" where args.count > 4:
      // baredit <width> <height> <scroll> <file for the window's number>
      let n = args.dropFirst().prefix(3).map { CGFloat(Double($0) ?? 0) }
      SettingsPageBar.open(test: (NSSize(width: n[0], height: n[1]), n[2]))
      try? "\(SettingsWindow.default.windowNumber)".write(toFile: args[4], atomically: true, encoding: .utf8)
    case "appicon" where args.count > 1:
      if let i = ISAAppIcon.all.first(where: { $0.id == args[1] }) { ISAAppIcon.choose(i) }
    case "appiconstyle" where args.count > 1:
      // appiconstyle <the style as JSON, no spaces>|reset
      ISAAppIcon.current.edit { $0 = (try? JSONDecoder().decode(ISAIconStyle.self, from: Data(args[1].utf8))) ?? ISAIconStyle() }
    case "appiconreport" where args.count > 1: try? ISAIconMotion.shared.report.write(toFile: args[1], atomically: true, encoding: .utf8)
    case "theme" where args.count > 1: ISATheme.character = ISACharacter(rawValue: args[1])
    case "themepress" where args.count > 1: _ = ISAThemeStudio.current?.press(args[1].replacingOccurrences(of: "_", with: " "))
    case "themefx" where args.count > 1: ISAThemeKey(rawValue: args[1]).map(face.previewTheme)
    case "themestats" where args.count > 1:
      let v = face.themeView
      try? String(format: "gpu %.2f ms cpu %.2f ms drawn %d", v?.gpuTime ?? 0, v?.cpuTime ?? 0, v?.drawn ?? 0).write(toFile: args[1], atomically: true, encoding: .utf8)
    case "tap" where args.count > 1, "rtap" where args.count > 1:
      // A real click, through the window: `tap <button's theme name>` or `tap seek <0…1>`; `rtap`: with the right button.
      let right = args[0] == "rtap"
      mainWindow.showUI()
      guard let win = window else { break }
      let spot = args[1] == "seek" ? NSPoint(x: seekBar.xInWindow(for: Double(args.dropFirst(2).first ?? "") ?? 0.5), y: face.convert(NSPoint(x: 0, y: seekBar.bandFrame.midY), to: nil).y)
        : ISAThemeKey(rawValue: args[1]).flatMap(face.button).map { face.convert(NSPoint(x: $0.coreFrame.midX, y: $0.coreFrame.midY), to: nil) }
      guard let spot else { break }
      func send(_ t: NSEvent.EventType) {
        NSEvent.mouseEvent(with: t, location: spot, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber, context: nil,
                           eventNumber: 0, clickCount: 1, pressure: t == .leftMouseDown || t == .rightMouseDown ? 1 : 0).map { NSApp.postEvent($0, atStart: false) }
      }
      send(right ? .rightMouseDown : .leftMouseDown)
      DispatchQueue.global().asyncAfter(deadline: .now() + 0.09) { DispatchQueue.main.async { send(right ? .rightMouseUp : .leftMouseUp) }; CFRunLoopWakeUp(CFRunLoopGetMain()) }
    case "themetrace" where args.count > 2:
      // themetrace <file> <seconds>
      face.themeView?.trace = []
      DispatchQueue.main.asyncAfter(deadline: .now() + (Double(args[2]) ?? 2)) {
        try? (self.face.themeView?.trace ?? []).joined(separator: "\n").write(toFile: args[1], atomically: true, encoding: .utf8)
        self.face.themeView?.trace = nil
      }
    case "window" where args.count > 5:
      // window <settings page or window name> <width> <height> <scroll> <file for its number>: behind everything, without taking focus
      let n = args[2...4].map { CGFloat(Double($0) ?? 0) }, app = AppDelegate.shared
      let named: [String: () -> NSWindow?] = ["about": { app.aboutWindow.window }, "history": { app.historyWindow.window }, "inspector": { app.inspector.window }, "log": { app.logWindow.window },
        "url": { app.openURLWindow.window }, "font": { app.fontPicker.window }, "filters": { app.vfWindow.window }, "welcome": { let c = PlayerCore.first.initialWindow!; if !c.loaded { c.createWindow() }; return c.window }]
      let w: NSWindow
      if let make = named[args[1]] { guard let x = make() else { return true }; w = x } else {
        let s = SettingsWindow.default
        s.navigateTo(page: args[1])
        w = s
      }
      if n[0] > 0 { w.setContentSize(NSSize(width: n[0], height: n[1])) }
      w.orderBack(nil)
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
        if let s = w as? SettingsWindow, let scroll = s.isaContentScroll { scroll.contentView.scroll(to: NSPoint(x: 0, y: n[2] - scroll.contentInsets.top)) }
        try? "\(w.windowNumber)".write(toFile: args[5], atomically: true, encoding: .utf8)
      }
    case "menu" where args.count > 2:
      // menu <title in the menu bar | app> <file>: a picture of it as a themed list; a third word chooses that item of any submenu
      guard let m = (args[1] == "app" ? NSApp.mainMenu?.items.first : NSApp.mainMenu?.items.first(where: { $0.title == args[1] }))?.submenu else { return true }
      if args.count > 3 {
        for sub in m.items.compactMap(\.submenu) { if let i = sub.items.firstIndex(where: { $0.title.hasPrefix(args[3]) }) { sub.update(); sub.performActionForItem(at: i) } }
      }
      let v = ISAMenuList.preview(m, lit: m.items.first { !$0.isSeparatorItem && $0.isEnabled }), h = NSWindow(contentRect: v.frame, styleMask: .borderless, backing: .buffered, defer: false)
      h.isReleasedWhenClosed = false
      h.contentView = v
      guard let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return true }
      v.cacheDisplay(in: v.bounds, to: r)
      try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: args[2]))
    case "bardrag" where args.count > 3:
      // bardrag <button> <tray> <place>: in the open Settings page, through the mouse path
      if let item = ISABarItem(rawValue: args[1]) { ISABarEditor.current?.arranger?.simulateDrag(item, zone: Int(args[2]) ?? 0, index: Int(args[3]) ?? 0) }
    case "barwheel" where args.count > 3:
      // barwheel main|second <hue> <saturation>
      ISABarEditor.current?.mixer?.simulateDrag(main: args[1] == "main", hue: CGFloat(Double(args[2]) ?? 0), saturation: CGFloat(Double(args[3]) ?? 0))
    case "barpick" where args.count > 2:
      // barpick <title, _ for spaces> <place or value>: a list, slider or switch on the open Settings page, as a click does it
      ISABarEditor.current?.simulatePick(args[1].replacingOccurrences(of: "_", with: " "), Double(args[2]) ?? 0)
    case "barskip" where args.count > 1: mainWindow.showUI(); skip(Double(args[1]) ?? 15)
    case "barstyle" where args.count > 1:
      try? JSONEncoder().encode(ISABarDesign.current).write(to: URL(fileURLWithPath: args[1]))
    default: return false
    }
    return true
  }

  func hidePreview() {
    hoverFraction = nil
    previewView.isHidden = true
    face.fadeTitleRow(false)
    face.hideTip()
  }

  /// Size of the picture over the seek bar, relative to the standard.
  static let previewSizes: [(name: String, value: Double)] = [("Small", 0.65), ("Medium", 1), ("Large", 1.35)]
  static var previewSize: Double {
    let v = UserDefaults.standard.double(forKey: "isaPreviewSize")
    return previewSizes.first { abs($0.value - v) < 0.01 }?.value ?? 1
  }

  private func updatePreview() {
    guard let f = hoverFraction, let duration = player.info.videoDuration?.second, duration > 0,
          !isHiddenOrHasHiddenAncestor, let host = superview else {
      previewView.isHidden = true
      face.fadeTitleRow(false)
      return
    }
    face.fadeTitleRow(true)
    let time = duration * f
    var text = VideoTime(time).stringRepresentation
    if let chapter = player.info.getChapter(forVideoTime: VideoTime(time)), !chapter.title.isEmpty,
       player.info.chapters.count > 1 {
      text = chapter.title + "\n" + text
    }
    if !showsScenes {
      // Not a word about scenes unless they were asked for.
    } else if let s = scene(at: f, duration: duration), let list = player.isaScenes.list {
      let name = list.title(of: s)
      text = "★ \(name.count > 26 ? name.prefix(25) + "…" : name)  \(ISASceneMarks.range(s))\n" + VideoTime(time).stringRepresentation
    } else if let a = player.isaScenes.list?.openStart, abs(a - time) < 5 / Double(max(1, seekBar.band.width)) * duration {
      text = "★ A scene starts here\n" + VideoTime(time).stringRepresentation
    }
    let preview = player.isaPreviews.preview(at: time)
    let image = preview.flatMap { crop($0.image) }

    // About a quarter of the window, so it is easy to read on a big screen.
    let s = scale
    let width = round(min(760, max(230, host.bounds.width * 0.25)) * CGFloat(Self.previewSize))
    var aspect = 16.0 / 9.0
    if let image { aspect = Double(image.width) / Double(max(1, image.height)) }
    else {
      let (w, h) = player.videoSizeForDisplay
      if w > 0, h > 0 { aspect = Double(w) / Double(h) }
    }
    aspect = min(3.2, max(0.5, aspect))
    var size = NSSize(width: width, height: round(width / aspect))
    let maxHeight = max(80, host.bounds.height - face.convert(seekBar.bandFrame, to: host).maxY - 70 * s)
    if size.height > maxHeight { size = NSSize(width: round(maxHeight * aspect), height: maxHeight) }

    let hasPicture = player.isaPreviews.isActive
    previewView.show(image: image, pending: !(preview?.exact ?? false), text: text, pictureSize: size, scale: s,
                     hasPicture: hasPicture)
    let centre = host.convert(NSPoint(x: seekBar.xInWindow(for: f), y: 0), from: nil).x
    let x = min(max(centre - previewView.frame.width / 2, 12 * s), host.bounds.width - previewView.frame.width - 12 * s)
    let seekTop = face.convert(seekBar.bandFrame, to: host).maxY
    previewView.setFrameOrigin(NSPoint(x: round(x), y: round(seekTop + 4 * s)))
    previewView.isHidden = false
  }

  /// With black bars removed, cut the same bars off the preview so the picture fills it.
  private func crop(_ image: CGImage) -> CGImage {
    guard player.info.isaBlackBars.enabled,
          let spec = player.mpv.getString(MPVOption.Video.videoCrop), !spec.isEmpty else { return image }
    // "WxH+X+Y" in source pixels.
    let parts = spec.split(whereSeparator: { "x+".contains($0) }).compactMap { Double($0) }
    let vw = Double(player.mpv.getInt(MPVProperty.videoParamsW)), vh = Double(player.mpv.getInt(MPVProperty.videoParamsH))
    guard parts.count == 4, vw > 0, vh > 0, player.mpv.getInt(MPVProperty.videoParamsRotate) == 0 else { return image }
    // video-params is the frame after the crop; the uncropped size is what the preview shows.
    let fullW = max(vw, parts[0] + parts[2]), fullH = max(vh, parts[1] + parts[3])
    let kx = Double(image.width) / fullW, ky = Double(image.height) / fullH
    let rect = CGRect(x: parts[2] * kx, y: parts[3] * ky, width: parts[0] * kx, height: parts[1] * ky).integral
    guard rect.width > 16, rect.height > 16 else { return image }
    return image.cropping(to: rect) ?? image
  }
}

// MARK: - Hooks in the player window

extension MainWindowController {
  /// Height of the bar for the current window width.
  var isaControlBarHeight: CGFloat {
    ISAControlBar.height(forWidth: window?.contentView?.bounds.width ?? 1150)
  }

  func isaInstallControlBar(in contentView: NSView) {
    guard ISAControlBar.enabled else { return }
    let bar = ISAControlBar(mainWindow: self)
    bar.translatesAutoresizingMaskIntoConstraints = false
    contentView.addSubview(bar, positioned: .above, relativeTo: oscFloatingView)
    contentView.addSubview(bar.previewView, positioned: .above, relativeTo: bar)
    if let center = bar.center {
      // Below the bar, so its panels and the seek preview cover the buttons, not the other way round.
      center.translatesAutoresizingMaskIntoConstraints = false
      contentView.addSubview(center, positioned: .below, relativeTo: bar)
      NSLayoutConstraint.activate([
        center.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
        center.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
        center.topAnchor.constraint(equalTo: contentView.topAnchor),
        center.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
      ])
    }
    let height = bar.heightAnchor.constraint(equalToConstant: isaControlBarHeight)
    NSLayoutConstraint.activate([
      bar.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
      bar.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
      bar.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
      height,
    ])
    isaControlBar = bar
    isaControlBarHeightConstraint = height
  }

  func isaUpdateControlBarHeight() {
    let h = isaControlBarHeight
    if isaControlBarHeightConstraint?.constant != h { isaControlBarHeightConstraint?.constant = h }
  }

  /// The window was resized, went full screen or moved to another screen.
  func isaControlBarWindowChanged() {
    guard let bar = isaControlBar else { return }
    isaUpdateControlBarHeight()
    bar.needsLayout = true
    bar.center?.needsLayout = true
    bar.closePanel(animated: false)
    bar.assistantPanel?.place()
  }
}

// MARK: - Centre controls (back 15 s, play / pause, forward 15 s)

/// A round, see-through button for the middle of the picture: a dark tinted disc with a fine light
/// edge, so the film shows through it and the white icon still reads on bright and dark scenes.
/// Drawn by hand, no blur: a blur behind it would make the compositor re-filter every 4K frame.
final class ISACenterButton: NSControl {
  var symbols: [String] { didSet { if symbols != oldValue { crossFade(); needsDisplay = true } } }
  /// Icon height relative to the disc.
  var iconRatio: CGFloat = 0.42
  /// Which way the icon turns when clicked: -1 back, 1 forward, 0 no turn (play / pause).
  var spinDirection: CGFloat = 0
  private var hovering = false { didSet { animate() } }
  private var pressed = false { didSet { animate() } }
  private var hoverAmount: CGFloat = 0
  private var pressAmount: CGFloat = 0
  /// 1 right after a click, eases back to 0: turns the arrow and sends a ring out.
  private var kick: CGFloat = 0
  private var timer: Timer?
  private var lastTick: CFTimeInterval = 0

  init(symbols: [String], toolTip: String) {
    self.symbols = symbols
    super.init(frame: .zero)
    wantsLayer = true
    self.toolTip = toolTip
    setAccessibilityLabel(toolTip)
    setAccessibilityRole(.button)
  }

  required init?(coder: NSCoder) { fatalError() }

  private func crossFade() {
    guard window != nil, let layer else { return }
    let fade = CATransition()
    fade.type = .fade
    fade.duration = 0.16
    layer.add(fade, forKey: "isa.symbol")
  }

  private func animate() {
    guard timer == nil else { return }
    lastTick = CACurrentMediaTime()
    let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
      guard let self else { timer.invalidate(); return }
      if !self.step() { timer.invalidate(); self.timer = nil }
      self.needsDisplay = true
    }
    timer = t
    RunLoop.main.add(t, forMode: .common)
  }

  private func step() -> Bool {
    let now = CACurrentMediaTime()
    let dt = CGFloat(min(0.05, now - lastTick))
    lastTick = now
    var moving = false
    func ease(_ v: inout CGFloat, _ target: CGFloat, _ time: CGFloat) {
      v += (target - v) * (1 - exp(-dt / time))
      if abs(target - v) < 0.004 { v = target } else { moving = true }
    }
    ease(&hoverAmount, hovering ? 1 : 0, hovering ? 0.06 : 0.14)
    ease(&pressAmount, pressed ? 1 : 0, pressed ? 0.03 : 0.1)
    ease(&kick, 0, 0.11)
    return moving
  }

  /// Played after a click (also from the keyboard test hook).
  func flash() {
    kick = 1
    animate()
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    // Only the disc itself is clickable, not the square around it.
    guard !isHidden, let superview else { return nil }
    let p = convert(point, from: superview)
    let r = min(bounds.width, bounds.height) / 2
    return hypot(p.x - bounds.midX, p.y - bounds.midY) <= r ? self : nil
  }

  override func updateTrackingAreas() {
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                   owner: self, userInfo: nil))
  }

  override func mouseEntered(with event: NSEvent) { hovering = true }
  override func mouseExited(with event: NSEvent) { hovering = false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }

  override func mouseDown(with event: NSEvent) {
    pressed = true
    while let e = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
      let inside = hitTest(superview?.convert(e.locationInWindow, from: nil) ?? .zero) != nil
      if e.type == .leftMouseUp {
        pressed = false
        if inside { flash(); sendAction(action, to: target) }
        break
      }
      pressed = inside
    }
  }

  override func draw(_ dirtyRect: NSRect) {
    let full = min(bounds.width, bounds.height)
    let center = NSPoint(x: bounds.midX, y: bounds.midY)
    // Ring that spreads out after a click.
    if kick > 0.01 {
      let rr = full / 2 * (0.86 + 0.14 * (1 - kick))
      let ring = NSBezierPath(ovalIn: NSRect(x: center.x - rr, y: center.y - rr, width: rr * 2, height: rr * 2))
      ring.lineWidth = max(1, full * 0.02)
      NSColor(white: 1, alpha: 0.35 * kick).setStroke()
      ring.stroke()
    }
    let d = full * 0.86 * (1 + 0.05 * hoverAmount - 0.06 * pressAmount)
    let disc = NSBezierPath(ovalIn: NSRect(x: center.x - d / 2, y: center.y - d / 2, width: d, height: d))
    // Dark see-through glass, a touch lighter at the top. `backdrop` 0 = icons only.
    let b = CGFloat(ISACenterControls.backdrop), glass = min(1, b / 0.22)
    if b > 0 || hoverAmount > 0.01 {
      NSColor(white: 0, alpha: b + 0.1 * hoverAmount + 0.08 * pressAmount).setFill()
      disc.fill()
      NSGradient(colors: [NSColor(white: 1, alpha: 0.09 * glass + 0.06 * hoverAmount), NSColor(white: 1, alpha: 0.01)])?
        .draw(in: disc, angle: -90)
      disc.lineWidth = max(1, full * 0.011)
      NSColor(white: 1, alpha: 0.2 * glass + 0.2 * hoverAmount).setStroke()
      disc.stroke()
    }

    let config = NSImage.SymbolConfiguration(pointSize: full * iconRatio * (1 + 0.04 * hoverAmount - 0.08 * pressAmount),
                                             weight: .semibold)
    guard let image = NSImage.sf(symbols, withConfiguration: config) else { return }
    let s = image.size
    let tinted = NSImage(size: s, flipped: false) { r in
      image.draw(in: r)
      NSColor.white.set()
      r.fill(using: .sourceAtop)
      return true
    }
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(white: 0, alpha: 0.45)
    shadow.shadowBlurRadius = full * 0.06
    shadow.shadowOffset = NSSize(width: 0, height: -full * 0.01)
    shadow.set()
    let turn = NSAffineTransform()
    turn.translateX(by: center.x, yBy: center.y)
    // A short turn in the arrow's own direction (a clockwise arrow turns clockwise).
    turn.rotate(byDegrees: -spinDirection * 28 * kick)
    turn.concat()
    tinted.draw(in: NSRect(x: -s.width / 2, y: -s.height / 2, width: s.width, height: s.height),
                from: .zero, operation: .sourceOver, fraction: 0.96 + 0.04 * hoverAmount)
    NSGraphicsContext.restoreGraphicsState()
  }
}

/// The three big buttons in the middle of the picture. Fades in and out with the control bar.
final class ISACenterControls: NSView {
  // Settings (Settings panel → Centre buttons), saved for every video.
  private static let d = UserDefaults.standard
  /// Show the buttons at all (chosen for each layout of the bar).
  static var enabled: Bool {
    get { ISABarDesign.current.centreButtons }
    set { ISABarDesign.edit { $0.centreButtons = newValue } }
  }
  /// How far back / forward a skip goes (centre buttons and the bar's skip buttons).
  static let skipChoices: [Double] = [5, 10, 15, 30, 60]
  static var skipSeconds: Double {
    get { let v = d.double(forKey: "isaSkipSeconds"); return skipChoices.contains(v) ? v : 15 }
    set { d.set(newValue, forKey: "isaSkipSeconds") }
  }
  /// Button size relative to the standard.
  static let sizeChoices: [(name: String, value: Double)] = [("Small", 0.75), ("Medium", 1.0), ("Large", 1.25)]
  static var sizeFactor: Double {
    get { let v = d.double(forKey: "isaCenterSize"); return sizeChoices.contains { $0.value == v } ? v : 1.0 }
    set { d.set(newValue, forKey: "isaCenterSize") }
  }
  /// Darkness of the round background, 0 (icons only) ... 0.6.
  static var backdrop: Double {
    get { d.object(forKey: "isaCenterBackdrop") == nil ? 0.22 : min(0.6, max(0, d.double(forKey: "isaCenterBackdrop"))) }
    set { d.set((newValue * 100).rounded() / 100, forKey: "isaCenterBackdrop") }
  }
  static func skipSymbols(back: Bool) -> [String] {
    let n = Int(skipSeconds)
    return back ? ["gobackward.\(n)", "gobackward"] : ["goforward.\(n)", "goforward"]
  }

  let backButton = ISACenterButton(symbols: ISACenterControls.skipSymbols(back: true), toolTip: "Back")
  let playButton = ISACenterButton(symbols: ["play.fill"], toolTip: "Play / Pause (Space)")
  let forwardButton = ISACenterButton(symbols: ISACenterControls.skipSymbols(back: false), toolTip: "Forward")
  /// Hidden when the window is too small for them or nothing is playing.
  private let row = NSView()
  var buttons: [ISACenterButton] { [backButton, playButton, forwardButton] }

  /// Buttons the mouse may be over right now (for the window's click and hide-timer checks).
  var shownButtons: [NSView] { isHidden || alphaValue < 0.05 || row.isHidden ? [] : buttons }

  /// Settings changed: new icons, size and look.
  func settingsChanged() {
    backButton.symbols = ISACenterControls.skipSymbols(back: true)
    forwardButton.symbols = ISACenterControls.skipSymbols(back: false)
    let skip = Int(ISACenterControls.skipSeconds)
    backButton.toolTip = "Back \(skip) seconds"
    forwardButton.toolTip = "Forward \(skip) seconds"
    buttons.forEach { $0.needsDisplay = true }
    needsLayout = true
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.masksToBounds = false
    addSubview(row)
    backButton.spinDirection = -1
    forwardButton.spinDirection = 1
    playButton.iconRatio = 0.4
    backButton.iconRatio = 0.46
    forwardButton.iconRatio = 0.46
    buttons.forEach { row.addSubview($0) }
    settingsChanged()
  }

  required init?(coder: NSCoder) { fatalError() }

  // Only the discs take clicks; the rest of the area belongs to the picture (click = pause etc.).
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard !isHidden, !row.isHidden else { return nil }
    let p = convert(point, from: superview)
    for b in buttons { if let hit = b.hitTest(convert(p, to: row)) { return hit } }
    return nil
  }

  func update(paused: Bool, active: Bool) {
    playButton.symbols = [paused ? "play.fill" : "pause.fill"]
    row.isHidden = !ISACenterControls.enabled || !active || bounds.width < 340 || bounds.height < 220
  }

  /// Width covered on the right (the assistant panel).
  var rightInset: CGFloat = 0 { didSet { if rightInset != oldValue { needsLayout = true } } }

  override func layout() {
    super.layout()
    // Same scale as the bar, so both grow together from a small window to a 6K screen.
    let s = ISAControlBar.scale(forWidth: bounds.width) * CGFloat(ISACenterControls.sizeFactor)
    let play = round(78 * s), skip = round(60 * s), gap = round(46 * s)
    let width = skip * 2 + play + gap * 2
    // In the middle of the picture, nudged up a little so it stays clear of the bar.
    let barHeight = ISAControlBar.height(forWidth: bounds.width)
    let cy = round(bounds.midY + min(barHeight * 0.25, 24 * s))
    // With the assistant panel open on the right, centre them in the picture left of it.
    let cx = (bounds.width - rightInset) / 2
    row.frame = NSRect(x: round(cx - width / 2), y: round(cy - play / 2), width: width, height: play)
    backButton.frame = NSRect(x: 0, y: (play - skip) / 2, width: skip, height: skip)
    playButton.frame = NSRect(x: skip + gap, y: 0, width: play, height: play)
    forwardButton.frame = NSRect(x: skip + gap + play + gap, y: (play - skip) / 2, width: skip, height: skip)
  }
}


// MARK: - Tests: every visible text

enum ISAUIText {
  private static func texts(in view: NSView, _ out: inout [String]) {
    if view.isHidden { return }
    switch view {
    case let v as NSPopUpButton: out += v.itemTitles
    case let v as NSButton: out.append(v.title); if let a = v.alternateTitle as String?, !a.isEmpty { out.append(a) }
    case let v as NSTextField: out.append(v.stringValue); out.append(v.placeholderString ?? "")
    case let v as NSTextView: out.append(v.string)
    case let v as NSTabView: v.tabViewItems.forEach { out.append($0.label); if let tv = $0.view { texts(in: tv, &out) } }
    case let v as NSSegmentedControl: (0..<v.segmentCount).forEach { out.append(v.label(forSegment: $0) ?? "") }
    default: break
    }
    if let tip = view.toolTip { out.append(tip) }
    if let t = view as? NSTableView {
      for r in 0..<min(t.numberOfRows, 200) {
        for c in 0..<t.numberOfColumns { if let cell = t.view(atColumn: c, row: r, makeIfNecessary: true) { texts(in: cell, &out) } }
      }
    }
    view.subviews.forEach { texts(in: $0, &out) }
  }
  private static func menu(_ m: NSMenu, _ path: String, _ out: inout [String]) {
    m.update()
    for item in m.items where !item.isSeparatorItem && !item.isHidden {
      out.append("menu \(path)>\(item.title)\t\(item.title)")
      if let tip = item.toolTip { out.append("menu \(path)>\(item.title)\t\(tip)") }
      if let sub = item.submenu { menu(sub, path + ">" + item.title, &out) }
    }
  }
  private static func add(_ place: String, _ list: [String], _ out: inout [String]) {
    for t in list where !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      out.append("\(place)\t\(t.replacingOccurrences(of: "\n", with: " "))")
    }
  }
  static func dump(to path: String) {
    var out: [String] = []
    if let m = NSApp.mainMenu { menu(m, "", &out) }
    for w in NSApp.windows where w.isVisible {
      var t: [String] = [w.title]; if let v = w.contentView { texts(in: v, &t) }; add("window \(w.title)", t, &out)
    }
    let welcome = PlayerCore.newPlayerCore.initialWindow!
    welcome.showWindow(nil)
    if let v = welcome.window?.contentView { var t: [String] = []; texts(in: v, &t); add("welcome", t, &out) }
    welcome.close()
    let delegate = AppDelegate.shared
    let about = delegate.aboutWindow
    about.showWindow(nil)
    if let v = about.window?.contentView { var t: [String] = []; texts(in: v, &t); add("about", t, &out) }
    about.close()
    let settings = SettingsWindow.default
    settings.show()
    for i in settings.pages.indices {
      settings.loadPage(at: i)
      settings.layoutIfNeeded()
      var t: [String] = []; if let v = settings.contentView { texts(in: v, &t) }
      add("settings page \(i)", t, &out)
    }
    settings.close()
    let old = delegate.preferenceWindowController
    old.showWindow(nil)
    for name in ["PrefGeneralViewController", "PrefUIViewController", "PrefCodecViewController", "PrefSubViewController",
                 "PrefNetworkViewController", "PrefControlViewController", "PrefKeyBindingViewController",
                 "PrefAdvancedViewController", "PrefPluginViewController", "PrefUtilsViewController"] {
      _ = old.openPreferenceView(withNibName: name)
      var t: [String] = []; if let v = old.window?.contentView { texts(in: v, &t) }
      add("old settings \(name)", t, &out)
    }
    old.close()
    try? out.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
  }
}
