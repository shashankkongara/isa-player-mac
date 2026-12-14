//
//  ISAAssistantPanel.swift
//  ISA Player
//
//  Isa's panel (Beta): a dark translucent column on the right of the picture in the style of the
//  control bar's panels, sized with the bar. A new chat shows Isa's orb with a few quiet
//  suggestions; once there is a conversation the orb moves into the header as a live indicator.
//  The bar at the bottom has the frame toggle, the question field, the microphone and send.
//  Answers show a small "Sources" row (collapsed), "Search deeper" and the model's name.
//  The gear shows the settings.
//
//  Voice: click the mic or the orb to talk (sends after a short silence), or hold I anywhere in
//  the window (sends on release). While listening the film is turned down; it is restored after.
//  Answers to spoken questions are read out (setting "Speak answers").
//
//  Typing in its fields never reaches the player's key bindings (see MainWindow), clicks inside it
//  never reach the picture, and it stays open when the controls fade.
//

import Cocoa

final class ISAAssistantPanel: NSView, NSTextFieldDelegate, NSTextViewDelegate {
  unowned let bar: ISAControlBar
  private var assistant: ISAAssistant { bar.mainWindow.player.isaAssistant }
  private var player: PlayerCore { bar.mainWindow.player }
  private(set) var scale: CGFloat

  private let effect = NSVisualEffectView()
  let headerOrb = ISAAssistantOrb()
  let bigOrb = ISAAssistantOrb()
  private let heading = NSTextField(labelWithString: ISAAssistant.displayName)
  private let gearButton = ISAPanelIconButton(symbol: "gearshape", tip: "Settings")
  private let clearButton = ISAPanelIconButton(symbol: "square.and.pencil", tip: "New chat")
  private let closeButton = ISAPanelIconButton(symbol: "xmark", tip: "Close (Esc)")
  private let watching = NSButton(title: "", target: nil, action: nil)
  private let titleField = NSTextField()
  private let chatScroll = NSScrollView()
  private let chatView = NSTextView()
  private let emptyLabel = NSTextField(labelWithString: "")
  private let chipScroll = NSScrollView()
  private let chipStrip = ISAFlippedView()
  private var chips: [ISAChip] = []
  private let inputBack = NSView()
  let input = NSTextField()
  private let frameButton = ISAPanelIconButton(symbol: "photo", tip: "Send the current frame with the question")
  private let micButton = ISAPanelIconButton(symbol: "mic", tip: "Talk (or hold I)")
  private let sendButton = ISAPanelIconButton(symbol: "arrow.up.circle.fill", tip: "Ask (Return)")
  let settings: ISAAssistantSettingsView
  private var showingSettings = false
  private var timer: Timer?
  private var clickMonitor: Any?
  private var attachFrame = false { didSet { frameButton.isOn = attachFrame } }
  private var pendingRender = false
  private var lastErrorCount = 0
  private var errorUntil: CFTimeInterval = 0
  private var preparedAt: Double?

  // Voice.
  private let listener = ISAAssistantListener()
  let speaker = ISAAssistantSpeaker()
  private(set) var isListening = false
  private var holdToTalk = false
  private var savedVolume: Double?
  private var speaking = false
  private var voiceError: String?
  /// For screenshots: pin the orb in one state (`script-message isa-assistant orb <state>`).
  var forcedOrbState: ISAAssistantOrb.State? { didSet { updateOrb() } }

  init(bar: ISAControlBar) {
    self.bar = bar
    self.scale = bar.scale
    settings = ISAAssistantSettingsView(scale: bar.scale)
    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    layer?.shadowColor = NSColor.black.cgColor
    layer?.shadowOpacity = 0.55
    layer?.shadowRadius = 18
    layer?.shadowOffset = CGSize(width: 0, height: -6)
    appearance = NSAppearance(named: .darkAqua)

    effect.material = .hudWindow
    effect.blendingMode = .withinWindow
    effect.state = .active
    effect.wantsLayer = true
    effect.layer?.masksToBounds = true
    effect.layer?.borderWidth = 1
    effect.layer?.borderColor = NSColor(white: 1, alpha: 0.12).cgColor
    addSubview(effect)

    heading.textColor = .white
    for v in [headerOrb, heading, gearButton, clearButton, closeButton, bigOrb] as [NSView] { effect.addSubview(v) }
    gearButton.onClick = { [weak self] in self?.toggleSettings() }
    clearButton.onClick = { [weak self] in self?.newChat() }
    closeButton.onClick = { [weak self] in self?.bar.closeAssistant() }
    headerOrb.onClick = { [weak self] in self?.orbClicked() }
    bigOrb.onClick = { [weak self] in self?.orbClicked() }
    headerOrb.toolTip = "Talk to \(ISAAssistant.displayName)"
    bigOrb.toolTip = headerOrb.toolTip

    watching.isBordered = false
    watching.alignment = .left
    watching.target = self
    watching.action = #selector(editTitle)
    watching.toolTip = "Click to correct the title (remembered for this file)"
    (watching.cell as? NSButtonCell)?.lineBreakMode = .byTruncatingTail
    effect.addSubview(watching)
    titleField.isHidden = true
    titleField.delegate = self
    titleField.placeholderString = "Title (e.g. The Raja Saab 2026, or Suits S04E06)"
    titleField.focusRingType = .none
    effect.addSubview(titleField)

    chatView.isEditable = false
    chatView.isSelectable = true
    chatView.drawsBackground = false
    chatView.isAutomaticLinkDetectionEnabled = false
    chatView.delegate = self
    chatView.linkTextAttributes = [.cursor: NSCursor.pointingHand]
    chatView.isVerticallyResizable = true
    chatView.autoresizingMask = [.width]
    chatView.textContainer?.widthTracksTextView = true
    chatScroll.documentView = chatView
    chatScroll.drawsBackground = false
    chatScroll.hasVerticalScroller = true
    chatScroll.scrollerStyle = .overlay
    chatScroll.autohidesScrollers = true
    chatScroll.borderType = .noBorder
    effect.addSubview(chatScroll)

    emptyLabel.alignment = .center
    emptyLabel.textColor = NSColor(white: 1, alpha: 0.5)
    emptyLabel.lineBreakMode = .byWordWrapping
    emptyLabel.maximumNumberOfLines = 3
    effect.addSubview(emptyLabel)

    settings.isHidden = true
    settings.onChange = { [weak self] in self?.render() }
    effect.addSubview(settings)

    chipScroll.documentView = chipStrip
    chipScroll.drawsBackground = false
    chipScroll.hasHorizontalScroller = false
    chipScroll.hasVerticalScroller = false
    chipScroll.horizontalScrollElasticity = .allowed
    chipScroll.verticalScrollElasticity = .none
    chipScroll.borderType = .noBorder
    effect.addSubview(chipScroll)
    for (i, title) in ISAAssistant.chips.enumerated() {
      let chip = ISAChip(title: title)
      chip.onClick = { [weak self] in self?.chipClicked(i) }
      chips.append(chip)
      chipStrip.addSubview(chip)
    }

    inputBack.wantsLayer = true
    inputBack.layer?.backgroundColor = NSColor(white: 1, alpha: 0.09).cgColor
    inputBack.layer?.borderWidth = 1
    inputBack.layer?.borderColor = NSColor(white: 1, alpha: 0.13).cgColor
    effect.addSubview(inputBack)
    input.isBordered = false
    input.drawsBackground = false
    input.focusRingType = .none
    input.textColor = .white
    input.placeholderString = "Ask \(ISAAssistant.displayName)…"
    input.delegate = self
    input.cell?.isScrollable = true
    input.cell?.wraps = false
    effect.addSubview(input)
    frameButton.onClick = { [weak self] in self?.attachFrame.toggle() }
    micButton.onClick = { [weak self] in self?.micClicked() }
    sendButton.onClick = { [weak self] in self?.sendOrStop() }
    sendButton.tint = ISAControlBar.accentHot
    for b in [frameButton, micButton, sendButton] { effect.addSubview(b) }

    listener.onText = { [weak self] text in self?.input.stringValue = text; self?.updateChips() }
    listener.onLevel = { [weak self] level in
      guard self?.forcedOrbState == nil else { return }
      self?.bigOrb.setLevel(level); self?.headerOrb.setLevel(level)
    }
    listener.onSilence = { [weak self] in
      guard let self, !self.holdToTalk else { return }
      self.finishListening(send: true)
    }
    listener.onError = { [weak self] error in
      guard let self else { return }
      self.voiceError = error.localizedDescription
      self.endListeningUI()
      self.render()
    }
    speaker.onSpeaking = { [weak self] on in self?.speaking = on; self?.updateOrb() }

    applyScale()
  }

  required init?(coder: NSCoder) { fatalError() }

  // MARK: Showing

  func show(in host: NSView) {
    host.addSubview(self, positioned: .above, relativeTo: nil)
    place()
    assistant.onChange = { [weak self] in self?.scheduleRender() }
    assistant.speaker = speaker
    assistant.refreshFile()
    assistant.lookUpTMDBIfNeeded()
    assistant.prepareFrame()
    if !ISAAssistantSettings.enabled { showingSettings = true }
    updateMode()
    render()
    timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
      guard let self else { return }
      self.updateWatching()
      // Paused on a new spot: draw that frame now, so a question about it doesn't wait.
      let p = self.player
      if p.info.state == .paused, let pos = p.info.videoPosition?.second, pos != self.preparedAt {
        self.preparedAt = pos
        self.assistant.prepareFrame()
      }
    }
    clickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] event in
      // A click outside the panel gives the keys back to the player (Space pauses again).
      guard let self, event.window === self.window else { return event }
      if !self.bounds.contains(self.convert(event.locationInWindow, from: nil)),
         let fr = self.window?.firstResponder as? NSView, fr.isDescendant(of: self) {
        self.window?.makeFirstResponder(nil)
      }
      return event
    }
    layer?.opacity = 1
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = 0
    fade.toValue = 1
    fade.duration = 0.18
    layer?.add(fade, forKey: "isa.fade")
    let grow = CASpringAnimation(keyPath: "transform.scale")
    grow.fromValue = 0.6
    grow.toValue = 1
    grow.damping = 14
    grow.initialVelocity = 4
    grow.duration = grow.settlingDuration
    bigOrb.layer?.add(grow, forKey: "isa.grow")
    window?.makeFirstResponder(ISAAssistantSettings.enabled ? input : nil)
  }

  func close() {
    if isListening { listener.cancel(); endListeningUI() }
    speaker.stop()
    if assistant.speaker === speaker { assistant.speaker = nil }
    timer?.invalidate()
    timer = nil
    if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
    clickMonitor = nil
    if assistant.onChange != nil { assistant.onChange = nil }
    if let fr = window?.firstResponder as? NSView, fr.isDescendant(of: self) { window?.makeFirstResponder(nil) }
    removeFromSuperview()
  }

  /// Right side of the picture, from near the top down to just above the control bar.
  func place() {
    guard let host = superview else { return }
    let newScale = bar.scale
    if newScale != scale { scale = newScale; settings.scale = newScale; applyScale() }
    let s = scale
    let margin = round(14 * s)
    let floor = bar.frame.maxY + round(4 * s)
    let top = host.bounds.height - round(40 * s)
    let width = min(round(400 * s), max(280, host.bounds.width * 0.42))
    frame = NSRect(x: host.bounds.width - width - margin, y: floor, width: width, height: max(220, top - floor))
    needsLayout = true
  }

  private func applyScale() {
    let s = scale
    effect.layer?.cornerRadius = 16 * s
    heading.font = .systemFont(ofSize: round(15 * s), weight: .semibold)
    for b in [gearButton, clearButton, closeButton, frameButton, micButton] { b.iconSize = round(14 * s) }
    sendButton.iconSize = round(22 * s)
    watching.font = .systemFont(ofSize: round(12 * s))
    titleField.font = .systemFont(ofSize: round(12.5 * s))
    input.font = .systemFont(ofSize: round(13.5 * s))
    emptyLabel.font = .systemFont(ofSize: round(12 * s))
    chips.forEach { $0.scale = s }
    inputBack.layer?.cornerRadius = round(19 * s)
    render()
  }

  override func layout() {
    super.layout()
    let s = scale
    effect.frame = bounds
    let w = bounds.width, h = bounds.height
    let pad = round(14 * s)
    // Header: orb (once there is a chat), name, buttons.
    let headerH = round(46 * s)
    let orbSize = round(22 * s)
    let chatting = !assistant.messages.isEmpty && !showingSettings
    headerOrb.frame = NSRect(x: pad, y: h - headerH + (headerH - orbSize) / 2, width: orbSize, height: orbSize)
    headerOrb.isHidden = !chatting
    let headH = ceil(heading.intrinsicContentSize.height)
    let headX = chatting ? headerOrb.frame.maxX + round(8 * s) : pad
    heading.frame = NSRect(x: headX, y: h - headerH + (headerH - headH) / 2, width: 160 * s, height: headH)
    let b = round(28 * s)
    var x = w - pad - b + round(4 * s)
    for button in [closeButton, gearButton, clearButton] {
      button.frame = NSRect(x: x, y: h - headerH + (headerH - b) / 2, width: b, height: b)
      x -= b + round(2 * s)
    }
    // Watching line.
    let lineH = round(20 * s)
    let lineY = h - headerH - lineH + round(4 * s)
    watching.frame = NSRect(x: pad, y: lineY, width: w - 2 * pad, height: lineH)
    titleField.frame = NSRect(x: pad, y: lineY - 2, width: w - 2 * pad, height: lineH + 4)

    // Input bar: frame · field · mic · send.
    let inputH = round(38 * s)
    let bottom = pad
    inputBack.frame = NSRect(x: pad, y: bottom, width: w - 2 * pad, height: inputH)
    let ib = round(30 * s)
    let iy = bottom + (inputH - ib) / 2
    frameButton.frame = NSRect(x: pad + round(4 * s), y: iy, width: ib, height: ib)
    sendButton.frame = NSRect(x: w - pad - ib - round(4 * s), y: iy, width: ib, height: ib)
    micButton.frame = NSRect(x: sendButton.frame.minX - ib, y: iy, width: ib, height: ib)
    let fieldH = ceil(input.intrinsicContentSize.height)
    input.frame = NSRect(x: frameButton.frame.maxX + round(4 * s), y: bottom + (inputH - fieldH) / 2,
                         width: micButton.frame.minX - frameButton.frame.maxX - round(8 * s), height: fieldH)

    // Suggestions: one quiet row that scrolls sideways.
    let chipH = round(22 * s)
    let gap = round(6 * s)
    var cx: CGFloat = 0
    for chip in chips {
      let cw = chip.preferredWidth
      chip.frame = NSRect(x: cx, y: 0, width: cw, height: chipH)
      cx += cw + gap
    }
    chipStrip.frame = NSRect(x: 0, y: 0, width: max(cx - gap, 1), height: chipH)
    let chipY = bottom + inputH + round(8 * s)
    chipScroll.frame = NSRect(x: pad, y: chipY, width: w - 2 * pad, height: chipH)

    let bodyTop = lineY - round(6 * s)
    let bodyBottom = bottom + inputH + round(6 * s)
    chatScroll.frame = NSRect(x: pad - round(4 * s), y: bodyBottom, width: w - 2 * pad + round(8 * s), height: max(40, bodyTop - bodyBottom))
    chatView.textContainerInset = NSSize(width: round(4 * s), height: round(6 * s))
    chatView.frame.size.width = chatScroll.contentSize.width
    settings.frame = NSRect(x: 0, y: bottom, width: w, height: max(40, bodyTop - bottom))

    // The big orb in the middle of an empty chat.
    let big = min(round(112 * s), (w - 2 * pad) * 0.42, max(40, (bodyTop - chipY - chipH) * 0.55))
    let midY = (bodyTop + chipY + chipH) / 2 + round(10 * s)
    bigOrb.frame = NSRect(x: (w - big) / 2, y: midY - big / 2, width: big, height: big)
    let labelW = w - 4 * pad
    let labelH = ceil(emptyLabel.sizeThatFits(NSSize(width: labelW, height: 200)).height)
    emptyLabel.frame = NSRect(x: 2 * pad, y: bigOrb.frame.minY - round(18 * s) - labelH, width: labelW, height: labelH)
  }

  // MARK: Mode

  private func toggleSettings() {
    showingSettings.toggle()
    if !showingSettings && !ISAAssistantSettings.enabled { showingSettings = true }
    updateMode()
  }

  func showSettings(_ on: Bool) {
    showingSettings = on
    updateMode()
  }

  private func updateMode() {
    gearButton.isOn = showingSettings
    settings.isHidden = !showingSettings
    if showingSettings { settings.reload() }
    for v in [chatScroll, inputBack, input, frameButton, micButton, sendButton] as [NSView] { v.isHidden = showingSettings }
    updateChips()
    updateEmpty()
    needsLayout = true
    if !showingSettings { window?.makeFirstResponder(input) }
  }

  private func updateChips() {
    let show = !showingSettings && assistant.messages.isEmpty && input.stringValue.isEmpty && !isListening
      && ISAAssistantSettings.enabled
    chipScroll.isHidden = !show
  }

  private func updateEmpty() {
    let empty = assistant.messages.isEmpty && !showingSettings
    let wasHidden = bigOrb.isHidden
    bigOrb.isHidden = !empty
    emptyLabel.isHidden = !empty
    chatScroll.isHidden = empty || showingSettings
    if wasHidden != bigOrb.isHidden { needsLayout = true }
    let p = ISAAssistantSettings.provider
    if let voiceError {
      emptyLabel.stringValue = voiceError
    } else if !ISAAssistantSettings.enabled {
      emptyLabel.stringValue = "\(ISAAssistant.displayName) is off. Turn it on in settings."
    } else if !ISAAssistantKeychain.usable(ISAAssistantKeychain.account(for: p)) {
      emptyLabel.stringValue = "Add your \(p.displayName) key in settings to start."
    } else if isListening {
      emptyLabel.stringValue = "Listening…"
    } else {
      emptyLabel.stringValue = ""
    }
  }

  // MARK: Actions

  private func newChat() {
    speaker.stop()
    assistant.clear()
    if showingSettings { showSettings(false) }
  }

  private func chipClicked(_ i: Int) {
    assistant.ask(ISAAssistant.chips[i], attachFrame: i <= 1 || attachFrame)
  }

  private func sendOrStop() {
    if isListening { finishListening(send: true); return }
    if assistant.isBusy { assistant.stop(); return }
    let q = input.stringValue
    guard !q.trimmingCharacters(in: .whitespaces).isEmpty else { return }
    input.stringValue = ""
    speaker.stop()
    assistant.ask(q, attachFrame: attachFrame)
    attachFrame = false
    updateChips()
  }

  func ask(_ q: String) {
    assistant.ask(q, attachFrame: attachFrame)
  }

  @objc private func editTitle() {
    titleField.stringValue = ISAAssistantSettings.titleOverride(for: assistant.fileKey) ?? assistant.name.display
    titleField.isHidden = false
    watching.isHidden = true
    window?.makeFirstResponder(titleField)
  }

  private func endTitleEdit(save: Bool) {
    if save { assistant.setTitle(titleField.stringValue.trimmingCharacters(in: .whitespaces)) }
    titleField.isHidden = true
    watching.isHidden = false
    window?.makeFirstResponder(input)
    updateWatching()
  }

  func controlTextDidChange(_ obj: Notification) {
    if (obj.object as? NSTextField) === input { updateChips(); updateSend() }
  }

  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    if control === titleField {
      if selector == #selector(insertNewline(_:)) { endTitleEdit(save: true); return true }
      if selector == #selector(cancelOperation(_:)) { endTitleEdit(save: false); return true }
      return false
    }
    if control === input {
      if selector == #selector(insertNewline(_:)) { sendOrStop(); return true }
      if selector == #selector(cancelOperation(_:)) {
        if isListening { listener.cancel(); endListeningUI(); input.stringValue = ""; return true }
        if speaking { speaker.stop(); return true }
        if input.stringValue.isEmpty { bar.closeAssistant() } else { input.stringValue = ""; updateChips() }
        return true
      }
    }
    return false
  }

  func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
    let url = (link as? URL) ?? (link as? String).flatMap(URL.init(string:))
    guard let url else { return true }
    if url.scheme == "isa-action" {
      let index = Int(url.lastPathComponent) ?? -1
      let messages = assistant.messages
      switch url.host {
      case "sources" where messages.indices.contains(index):
        toggleSources(messages[index])
      case "deeper" where messages.indices.contains(index):
        speaker.stop()
        assistant.askDeeper(messages[index])
      case "settings":
        showSettings(true)
      default: break
      }
      return true
    }
    guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return true }
    NSWorkspace.shared.open(url)
    return true
  }

  /// Opens or closes one answer's Sources row with a short fade of the chat.
  func toggleSources(_ message: ISAAssistantMessage) {
    message.sourcesOpen.toggle()
    let fade = CATransition()
    fade.type = .fade
    fade.duration = 0.18
    chatView.layer?.add(fade, forKey: "isa.sources")
    render(keepScroll: true)
  }

  // MARK: Voice

  private func orbClicked() {
    if isListening { finishListening(send: true); return }
    if speaking { speaker.stop(); return }
    startListening(hold: false)
  }

  private func micClicked() {
    if isListening { finishListening(send: true) } else { startListening(hold: false) }
  }

  /// `hold`: hold-to-talk with the I key (sends on release); otherwise sends after a short silence.
  func startListening(hold: Bool) {
    guard !isListening, ISAAssistantSettings.enabled else { return }
    if showingSettings { showSettings(false) }
    speaker.stop()
    if assistant.isBusy { assistant.stop() }
    voiceError = nil
    holdToTalk = hold
    isListening = true
    input.stringValue = ""
    input.placeholderString = "Listening…"
    micButton.isOn = true
    micButton.symbol = "mic.fill"
    micButton.tint = ISAControlBar.accentHot
    // Turn the film down while listening (restored exactly afterwards).
    if !player.mpv.getFlag(MPVOption.Audio.mute) {
      let v = player.mpv.getDouble(MPVOption.Audio.volume)
      savedVolume = v
      player.mpv.setDouble(MPVOption.Audio.volume, v * 0.25)
    }
    listener.start()
    updateChips()
    updateEmpty()
    updateOrb()
  }

  /// Stops listening; sends what was said when `send` is set.
  func finishListening(send: Bool) {
    guard isListening else { return }
    let wasPlaying = player.info.state == .playing
    endListeningUI()
    listener.stop { [weak self] text in
      guard let self else { return }
      self.input.stringValue = ""
      self.updateChips()
      guard send, !text.isEmpty else { self.render(); return }
      // A question about the picture is about the frame that was on screen: hold it there.
      if wasPlaying, ISAAssistant.wantsFrame(text) { self.player.pause() }
      self.assistant.ask(text, attachFrame: self.attachFrame, spoken: true)
      self.attachFrame = false
    }
  }

  private func endListeningUI() {
    isListening = false
    holdToTalk = false
    input.placeholderString = "Ask \(ISAAssistant.displayName)…"
    micButton.isOn = false
    micButton.symbol = "mic"
    micButton.tint = .white
    if let v = savedVolume { player.mpv.setDouble(MPVOption.Audio.volume, v) }
    savedVolume = nil
    updateEmpty()
    updateOrb()
  }

  /// The I key: a tap opens or closes the panel (or stops speaking); holding it talks.
  func stopSpeakingIfNeeded() -> Bool {
    guard speaking else { return false }
    speaker.stop()
    return true
  }

  private func updateOrb() {
    var state: ISAAssistantOrb.State = .idle
    if let forcedOrbState { state = forcedOrbState }
    else if isListening { state = .listening }
    else if assistant.isBusy {
      state = (assistant.messages.last?.text.isEmpty ?? true) ? .thinking : .answering
    } else if speaking { state = .answering }
    else {
      let errors = assistant.messages.filter { $0.error != nil }.count
      if errors > lastErrorCount { errorUntil = CACurrentMediaTime() + 1.4 }
      lastErrorCount = errors
      if CACurrentMediaTime() < errorUntil { state = .error }
    }
    bigOrb.state = state
    headerOrb.state = state
  }

  // MARK: Rendering

  private func updateWatching() {
    let p = bar.mainWindow.player
    let pos = VideoTime(p.info.videoPosition?.second ?? 0).stringRepresentation
    var title = assistant.name.display
    if let t = assistant.tmdb, ISAAssistantSettings.titleOverride(for: assistant.fileKey) == nil {
      title = t.title + (t.year.map { " (\($0))" } ?? "")
      if let n = assistant.name.season, let e = assistant.name.episode { title += String(format: " · S%02dE%02d", n, e) }
    }
    let s = scale
    let text = NSMutableAttributedString(string: title, attributes: [
      .font: NSFont.systemFont(ofSize: round(12 * s), weight: .medium), .foregroundColor: NSColor(white: 1, alpha: 0.7)])
    text.append(NSAttributedString(string: "  ·  \(pos)", attributes: [
      .font: NSFont.monospacedDigitSystemFont(ofSize: round(12 * s), weight: .regular), .foregroundColor: NSColor(white: 1, alpha: 0.4)]))
    let para = NSMutableParagraphStyle()
    para.lineBreakMode = .byTruncatingTail
    text.addAttribute(.paragraphStyle, value: para, range: NSRange(location: 0, length: text.length))
    watching.attributedTitle = text
  }

  private func scheduleRender() {
    guard !pendingRender else { return }
    pendingRender = true
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
      self?.pendingRender = false
      self?.render()
    }
  }

  private func updateSend() {
    let busy = assistant.isBusy
    sendButton.symbol = busy ? "stop.circle.fill" : "arrow.up.circle.fill"
    sendButton.toolTip = busy ? "Stop" : "Ask (Return)"
    sendButton.alphaValue = busy || !input.stringValue.isEmpty || isListening ? 1 : 0.45
  }

  func render(keepScroll: Bool = false) {
    updateWatching()
    updateSend()
    updateChips()
    updateEmpty()
    updateOrb()
    needsLayout = true
    guard !showingSettings else { return }
    let clip = chatScroll.contentView
    let atBottom = clip.bounds.maxY >= chatView.frame.height - 30
    let scrollY = clip.bounds.origin.y
    let width = max(100, chatScroll.contentSize.width - 2 * chatView.textContainerInset.width - 10)
    chatView.textStorage?.setAttributedString(ISAAssistantChatRenderer(scale: scale, width: width)
      .render(assistant.messages))
    chatView.sizeToFit()
    if keepScroll { clip.scroll(to: NSPoint(x: 0, y: scrollY)); chatScroll.reflectScrolledClipView(clip) }
    else if atBottom { chatView.scrollToEndOfDocument(nil) }
  }

  // Clicks and scrolls inside the panel stay inside it.
  override func mouseDown(with event: NSEvent) {}
  override func rightMouseDown(with event: NSEvent) {}
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }
}

// MARK: - Suggestion chip

final class ISAChip: NSView {
  let title: String
  var onClick: (() -> Void)?
  var scale: CGFloat = 1 { didSet { update() } }
  private let label = NSTextField(labelWithString: "")
  private var hovering = false { didSet { update() } }

  init(title: String) {
    self.title = title
    super.init(frame: .zero)
    wantsLayer = true
    layer?.borderWidth = 1
    addSubview(label)
    setAccessibilityRole(.button)
    setAccessibilityLabel(title)
    update()
  }

  required init?(coder: NSCoder) { fatalError() }

  var preferredWidth: CGFloat { ceil(label.intrinsicContentSize.width) + round(18 * scale) }

  private func update() {
    label.stringValue = title
    label.font = .systemFont(ofSize: round(11 * scale))
    label.textColor = NSColor(white: 1, alpha: hovering ? 0.95 : 0.66)
    layer?.backgroundColor = NSColor(white: 1, alpha: hovering ? 0.12 : 0.05).cgColor
    layer?.borderColor = NSColor(white: 1, alpha: 0.10).cgColor
    needsLayout = true
  }

  override func layout() {
    super.layout()
    layer?.cornerRadius = bounds.height / 2
    let h = ceil(label.intrinsicContentSize.height)
    label.frame = NSRect(x: round(9 * scale), y: (bounds.height - h) / 2, width: bounds.width - round(18 * scale) + 2, height: h)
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
    if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?() }
  }
}

// MARK: - Chat as attributed text

struct ISAAssistantChatRenderer {
  let scale: CGFloat
  let width: CGFloat

  private var body: NSFont { .systemFont(ofSize: round(13.5 * scale)) }
  private var small: NSFont { .systemFont(ofSize: round(11 * scale)) }
  private var meta: NSFont { .systemFont(ofSize: round(10.5 * scale)) }
  private static let link = NSColor(srgbRed: 1, green: 0.62, blue: 0.47, alpha: 1)

  func render(_ messages: [ISAAssistantMessage]) -> NSAttributedString {
    let out = NSMutableAttributedString()
    for (i, m) in messages.enumerated() {
      if i > 0 {
        // More room before a new question than between a question and its answer.
        let gap: CGFloat = m.role == .user ? 14 : 4
        out.append(text("\n", font: .systemFont(ofSize: round(gap * scale)), color: .clear, spacing: 0))
      }
      switch m.role {
      case .user: renderUser(m, into: out)
      case .assistant, .notice: renderAssistant(m, index: i, into: out)
      }
    }
    return out
  }

  private func paragraph(alignment: NSTextAlignment = .left, spacing: CGFloat = 3) -> NSMutableParagraphStyle {
    let p = NSMutableParagraphStyle()
    p.alignment = alignment
    p.paragraphSpacing = spacing * scale
    p.lineSpacing = 2 * scale
    return p
  }

  private func text(_ s: String, font: NSFont, color: NSColor, alignment: NSTextAlignment = .left, spacing: CGFloat = 3,
                    extra: [NSAttributedString.Key: Any] = [:]) -> NSAttributedString {
    var attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color,
                                                .paragraphStyle: paragraph(alignment: alignment, spacing: spacing)]
    for (k, v) in extra { attrs[k] = v }
    return NSAttributedString(string: s, attributes: attrs)
  }

  private func renderUser(_ m: ISAAssistantMessage, into out: NSMutableAttributedString) {
    if let thumb = m.thumbnail {
      let attachment = NSTextAttachment()
      let w = min(round(170 * scale), width * 0.6)
      let h = round(w * thumb.size.height / max(1, thumb.size.width))
      let r = round(7 * scale)
      let image = NSImage(size: NSSize(width: w, height: h), flipped: false) { rect in
        NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).addClip()
        thumb.draw(in: rect)
        return true
      }
      attachment.image = image
      attachment.bounds = NSRect(x: 0, y: 0, width: w, height: h)
      let a = NSMutableAttributedString(attachment: attachment)
      a.addAttribute(.paragraphStyle, value: paragraph(alignment: .right, spacing: 2), range: NSRange(location: 0, length: a.length))
      out.append(a)
      let t = m.frameTime.map { VideoTime($0).stringRepresentation } ?? ""
      out.append(text("\n" + t + "\n", font: meta, color: NSColor(white: 1, alpha: 0.38), alignment: .right, spacing: 4))
    }
    let q = m.deep ? m.text + "  ·  deeper" : m.text
    out.append(text(q + "\n", font: .systemFont(ofSize: round(13.5 * scale), weight: .semibold),
                    color: .white, alignment: .right, spacing: 4))
    if let note = m.note {
      out.append(text(note + "\n", font: small, color: NSColor(white: 1, alpha: 0.5), alignment: .right))
    }
  }

  private func renderAssistant(_ m: ISAAssistantMessage, index: Int, into out: NSMutableAttributedString) {
    if !m.text.isEmpty {
      out.append(ISAMarkdown.render(m.text.trimmingCharacters(in: .whitespacesAndNewlines), font: body,
                                    color: NSColor(white: 1, alpha: 0.93), paragraph: paragraph(spacing: 5), scale: scale))
      out.append(text("\n", font: body, color: .white, spacing: 3))
    }
    if let status = m.status, m.streaming {
      out.append(text(status + "\n", font: small, color: NSColor(white: 1, alpha: 0.5)))
    }
    if let error = m.error {
      out.append(text(error + "\n", font: small, color: NSColor(srgbRed: 1, green: 0.58, blue: 0.52, alpha: 1)))
    }
    if let note = m.note {
      out.append(text(note + "\n", font: small, color: NSColor(white: 1, alpha: 0.55)))
    }
    // Lookup evidence when the model didn't name anyone (or failed).
    if let lookup = m.lookup, m.note?.contains("image search found") == true {
      if !lookup.bestGuesses.isEmpty {
        out.append(text("Best guess: " + lookup.bestGuesses.joined(separator: ", ") + "\n", font: small, color: NSColor(white: 1, alpha: 0.8)))
      }
      if !lookup.entities.isEmpty {
        out.append(text("Matches: " + lookup.entities.prefix(6).map { $0.0 }.joined(separator: ", ") + "\n", font: small,
                        color: NSColor(white: 1, alpha: 0.8)))
      }
    }
    guard !m.streaming else { return }
    // Meta line: Sources ▸ · Search deeper            Model name
    let hasSources = !m.sources.isEmpty || !m.suggestions.isEmpty || (m.lookup?.pages.isEmpty == false)
    let line = NSMutableAttributedString()
    let para = paragraph(spacing: 2)
    para.tabStops = [NSTextTab(textAlignment: .right, location: width)]
    let quiet = NSColor(white: 1, alpha: 0.42)
    func action(_ title: String, _ url: String) -> NSAttributedString {
      NSAttributedString(string: title, attributes: [.font: meta, .foregroundColor: NSColor(white: 1, alpha: 0.6),
                                                     .link: URL(string: url)!, .paragraphStyle: para])
    }
    if hasSources { line.append(action("Sources " + (m.sourcesOpen ? "▾" : "▸"), "isa-action://sources/\(index)")) }
    if !m.deep, !m.text.isEmpty, m.error == nil {
      if line.length > 0 { line.append(NSAttributedString(string: "   ", attributes: [.font: meta, .paragraphStyle: para])) }
      line.append(action("Search deeper", "isa-action://deeper/\(index)"))
    }
    if let model = m.provider, !m.text.isEmpty {
      line.append(NSAttributedString(string: "\t" + model, attributes: [.font: meta, .foregroundColor: NSColor(white: 1, alpha: 0.3),
                                                                        .paragraphStyle: para]))
    }
    if line.length > 0 {
      line.append(NSAttributedString(string: "\n", attributes: [.font: meta, .foregroundColor: quiet, .paragraphStyle: para]))
      out.append(line)
    }
    if hasSources && m.sourcesOpen { renderSources(m, into: out) }
  }

  /// Site names only, as links, wrapping in a few lines; Gemini's search suggestions under them.
  private func renderSources(_ m: ISAAssistantMessage, into out: NSMutableAttributedString) {
    let para = paragraph(spacing: 3)
    para.lineSpacing = 3 * scale
    let row = NSMutableAttributedString()
    var seen = Set<String>()
    var items: [(String, URL)] = []
    for s in m.sources {
      guard let url = URL(string: s.url) else { continue }
      let name = ISAAssistantChatRenderer.siteName(s)
      if seen.insert(name).inserted { items.append((name, url)) }
    }
    if let pages = m.lookup?.pages, m.note?.contains("image search found") == true {
      for p in pages.prefix(4) {
        guard let url = URL(string: p.url) else { continue }
        let name = ISAAssistantChatRenderer.siteName(p)
        if seen.insert(name).inserted { items.append((name, url)) }
      }
    }
    for (i, item) in items.prefix(10).enumerated() {
      if i > 0 { row.append(NSAttributedString(string: "  ·  ", attributes: [.font: small, .foregroundColor: NSColor(white: 1, alpha: 0.3), .paragraphStyle: para])) }
      row.append(NSAttributedString(string: item.0, attributes: [.font: small, .foregroundColor: ISAAssistantChatRenderer.link,
                                                                 .link: item.1, .toolTip: item.1.absoluteString, .paragraphStyle: para]))
    }
    if row.length > 0 {
      row.append(NSAttributedString(string: "\n", attributes: [.font: small, .paragraphStyle: para]))
      out.append(row)
    }
    if !m.suggestions.isEmpty {
      let s = NSMutableAttributedString(string: "Search  ", attributes: [.font: small, .foregroundColor: NSColor(white: 1, alpha: 0.4), .paragraphStyle: para])
      for (i, q) in m.suggestions.prefix(3).enumerated() {
        if i > 0 { s.append(NSAttributedString(string: "  ·  ", attributes: [.font: small, .foregroundColor: NSColor(white: 1, alpha: 0.3), .paragraphStyle: para])) }
        let url = URL(string: "https://www.google.com/search?q=" + (q.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? q))!
        s.append(NSAttributedString(string: q, attributes: [.font: small, .foregroundColor: ISAAssistantChatRenderer.link, .link: url,
                                                            .paragraphStyle: para]))
      }
      s.append(NSAttributedString(string: "\n", attributes: [.font: small, .paragraphStyle: para]))
      out.append(s)
    }
  }

  /// "en.wikipedia.org" → "Wikipedia"-ish short names; Gemini's redirect links carry the site in the title.
  static func siteName(_ s: ISAAssistantSource) -> String {
    var host = URL(string: s.url)?.host ?? s.url
    if host.contains("vertexaisearch") || host.contains("google.com"), let t = s.title, !t.isEmpty, !t.contains(" ") { host = t }
    host = host.replacingOccurrences(of: #"^(www|m|en)\."#, with: "", options: .regularExpression)
    return host
  }
}

/// Just enough Markdown for chat answers: **bold**, *italic*, `code`, [links](url), headings and
/// bullet lists. Uses Foundation's inline parser per line.
enum ISAMarkdown {
  static func render(_ source: String, font: NSFont, color: NSColor, paragraph: NSParagraphStyle, scale: CGFloat = 1) -> NSAttributedString {
    let out = NSMutableAttributedString()
    let lines = source.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty || false }
    let bulletIndent = round(font.pointSize * 1.15)
    for (i, raw) in lines.enumerated() {
      var line = raw
      var lineFont = font
      let para = (paragraph.mutableCopy() as! NSMutableParagraphStyle)
      if let r = line.range(of: #"^#{1,6}\s+"#, options: .regularExpression) {
        line.removeSubrange(r)
        lineFont = NSFont.systemFont(ofSize: font.pointSize, weight: .semibold)
      } else if let r = line.range(of: #"^\s*[-*•]\s+"#, options: .regularExpression) {
        line.replaceSubrange(r, with: "•\t")
        para.tabStops = [NSTextTab(textAlignment: .left, location: bulletIndent)]
        para.headIndent = bulletIndent
        para.paragraphSpacing = round(3 * scale)
      } else if let r = line.range(of: #"^\s*\d+[.)]\s+"#, options: .regularExpression) {
        let number = line[r].trimmingCharacters(in: .whitespaces)
        line.replaceSubrange(r, with: number + "\t")
        para.tabStops = [NSTextTab(textAlignment: .left, location: bulletIndent * 1.3)]
        para.headIndent = bulletIndent * 1.3
        para.paragraphSpacing = round(3 * scale)
      }
      let parsed = (try? AttributedString(markdown: line, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
        ?? AttributedString(line)
      for run in parsed.runs {
        let piece = String(parsed[run.range].characters)
        var f = lineFont
        var c = color
        if let intent = run.inlinePresentationIntent {
          if intent.contains(.stronglyEmphasized) { f = NSFont.systemFont(ofSize: f.pointSize, weight: .semibold); c = .white }
          if intent.contains(.emphasized) { f = NSFontManager.shared.convert(f, toHaveTrait: .italicFontMask) }
          if intent.contains(.code) { f = .monospacedSystemFont(ofSize: font.pointSize * 0.92, weight: .regular) }
        }
        var attrs: [NSAttributedString.Key: Any] = [.font: f, .foregroundColor: c, .paragraphStyle: para]
        if let link = run.link, ["http", "https"].contains(link.scheme?.lowercased() ?? "") {
          attrs[.link] = link
          attrs[.foregroundColor] = NSColor(srgbRed: 1, green: 0.62, blue: 0.47, alpha: 1)
        }
        out.append(NSAttributedString(string: piece, attributes: attrs))
      }
      if i < lines.count - 1 {
        out.append(NSAttributedString(string: "\n", attributes: [.font: font, .paragraphStyle: para]))
      }
    }
    return out
  }
}

// MARK: - Small icon button

final class ISAPanelIconButton: NSView {
  var symbol: String { didSet { if symbol != oldValue { updateImage() } } }
  var iconSize: CGFloat = 14 { didSet { updateImage() } }
  var tint: NSColor = .white { didSet { updateImage() } }
  var isOn = false { didSet { updateBackground() } }
  var onClick: (() -> Void)?
  private let image = NSImageView()
  private var hovering = false { didSet { updateBackground() } }

  init(symbol: String, tip: String) {
    self.symbol = symbol
    super.init(frame: .zero)
    wantsLayer = true
    toolTip = tip
    addSubview(image)
    setAccessibilityRole(.button)
    setAccessibilityLabel(tip)
    updateImage()
  }

  required init?(coder: NSCoder) { fatalError() }

  private func updateImage() {
    image.image = NSImage(systemSymbolName: symbol, accessibilityDescription: toolTip)?
      .withSymbolConfiguration(.init(pointSize: iconSize, weight: .medium))
    image.contentTintColor = tint
    needsLayout = true
  }

  private func updateBackground() {
    layer?.backgroundColor = NSColor(white: 1, alpha: isOn ? 0.2 : hovering ? 0.12 : 0).cgColor
  }

  override func layout() {
    super.layout()
    layer?.cornerRadius = bounds.height / 2
    let s = image.intrinsicContentSize
    image.frame = NSRect(x: (bounds.width - s.width) / 2, y: (bounds.height - s.height) / 2, width: s.width, height: s.height)
  }

  override func updateTrackingAreas() {
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
  }

  override func mouseEntered(with event: NSEvent) { hovering = true }
  override func mouseExited(with event: NSEvent) { hovering = false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    layer?.backgroundColor = NSColor(white: 1, alpha: 0.3).cgColor
    while let e = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
      if e.type == .leftMouseUp {
        updateBackground()
        if bounds.contains(convert(e.locationInWindow, from: nil)) { onClick?() }
        return
      }
    }
  }
}
