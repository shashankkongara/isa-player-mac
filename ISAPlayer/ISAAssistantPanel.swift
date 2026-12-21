//
//  ISAAssistantPanel.swift
//  ISA Player
//
//  Isa's panel: a dark translucent column on the right of the picture in the style of the
//  control bar's panels, sized with the bar. It opens out of the sparkle button: a round reveal
//  from the button, the orb blooming in the middle, then the bar and suggestions sliding in.
//  A new chat shows the orb and a few quiet suggestions (wrapped, never cut off); once there is a
//  conversation the orb moves into the header as a live indicator. Header: new chat, clear chat,
//  settings, close. The bar at the bottom has the frame toggle, the question field (grows for long
//  questions; Shift-Return for a new line), the microphone and send.
//
//  Voice: click the mic or the orb and speak; Isa sends after a short pause. The film is turned down
//  while listening and restored exactly. Answers to spoken questions are read out ("Speak answers").
//
//  Typing: while a field here has the keyboard, every key without ⌘ goes to it (MainWindow), so no
//  player shortcut can fire. Clicks inside never reach the picture; a click on the picture gives
//  the keys back to the player. The panel stays open when the controls fade.
//

import Cocoa

final class ISAAssistantPanel: NSView, ISASkinned, NSTextFieldDelegate, NSTextViewDelegate {
  unowned let bar: ISAControlBar
  private var assistant: ISAAssistant { bar.mainWindow.player.isaAssistant }
  private var player: PlayerCore { bar.mainWindow.player }
  private(set) var scale: CGFloat

  private let effect = NSVisualEffectView()
  /// Dark tint over the blur: how see-through the panel is (Settings → Appearance → Background).
  private let tint = NSView()
  let headerOrb = ISAAssistantOrb()
  let bigOrb = ISAAssistantOrb()
  private let heading = NSTextField(labelWithString: ISAAssistant.displayName)
  private let newChatButton = ISAPanelIconButton(symbol: "square.and.pencil", tip: "New chat")
  private let clearButton = ISAPanelIconButton(symbol: "trash", tip: "Clear chat")
  private let historyButton = ISAPanelIconButton(symbol: "clock.arrow.circlepath", tip: "History")
  private let gearButton = ISAPanelIconButton(symbol: "gearshape", tip: "Settings")
  private let closeButton = ISAPanelIconButton(symbol: "xmark", tip: "Close")
  private let watching = NSButton(title: "", target: nil, action: nil)
  private let titleField = NSTextField()
  /// The chat as it is shown (test hook: no tool names or results may appear).
  private(set) var renderedChatText = ""
  private let chatScroll = NSScrollView()
  private let chatView = NSTextView()
  private let emptyLabel = NSTextField(labelWithString: "")
  private let chipBox = ISAFlippedView()
  private var chips: [ISAChip] = []
  private let banner = ISAVoiceBanner()
  private let inputBack = NSView()
  let input = NSTextField()
  private let frameButton = ISAPanelIconButton(symbol: "photo", tip: "Send the current frame with the question")
  private let micButton = ISAPanelIconButton(symbol: "mic", tip: "Talk to Isa")
  private let sendButton = ISAPanelIconButton(symbol: "arrow.up.circle.fill", tip: "Ask (Return)")
  let settings: ISAAssistantSettingsView
  let historyView: ISAAssistantHistoryView
  private var showingSettings = false
  private var showingHistory = false
  /// Settings or history fill the panel instead of the chat.
  private var onOtherPage: Bool { showingSettings || showingHistory }
  /// The film's volume before Isa started speaking (restored when she stops).
  private var duckedVolume: Double?
  /// The chat keeps the newest message in view (off while he reads further up).
  private var followLatest = true
  private var renderedCount = 0
  private var programmaticScroll = false
  private var timer: Timer?
  private var clickMonitor: Any?
  private var resignObserver: Any?
  private var attachFrame = false { didSet { frameButton.isOn = attachFrame } }
  private var pendingRender = false
  private var lastErrorCount = 0
  private var errorUntil: CFTimeInterval = 0
  private var preparedAt: Double?
  private var lastFileKey = ""
  /// The question field had the keyboard when the window lost focus (restored when it comes back).
  private(set) var hadTextFocus = false
  private var closing = false

  // Voice.
  private let listener = ISAAssistantListener()
  let speaker = ISAAssistantSpeaker()
  private(set) var isListening = false
  private var savedVolume: Double?
  private var speaking = false
  private var voiceError: ISAVoiceError?
  /// For screenshots: pin the orb in one state (`script-message isa-assistant orb <state>`).
  var forcedOrbState: ISAAssistantOrb.State? { didSet { updateOrb() } }

  init(bar: ISAControlBar) {
    self.bar = bar
    self.scale = bar.scale
    settings = ISAAssistantSettingsView(scale: bar.scale)
    historyView = ISAAssistantHistoryView(scale: bar.scale)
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
    tint.wantsLayer = true
    effect.addSubview(tint)

    heading.textColor = .white
    for v in [headerOrb, heading, newChatButton, historyButton, clearButton, gearButton, closeButton, bigOrb] as [NSView] { effect.addSubview(v) }
    newChatButton.onClick = { [weak self] in self?.newChat() }
    historyButton.onClick = { [weak self] in self?.toggleHistory() }
    clearButton.onClick = { [weak self] in self?.clearChat() }
    gearButton.onClick = { [weak self] in self?.toggleSettings() }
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
    titleField.isBezeled = false
    titleField.drawsBackground = true
    titleField.backgroundColor = NSColor(white: 1, alpha: 0.1)
    titleField.textColor = .white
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
    chatScroll.contentView.postsBoundsChangedNotifications = true
    NotificationCenter.default.addObserver(self, selector: #selector(chatScrolled(_:)),
                                           name: NSView.boundsDidChangeNotification, object: chatScroll.contentView)
    // The text view grows on its own as it lays out lines; keep following the newest one.
    chatView.postsFrameChangedNotifications = true
    NotificationCenter.default.addObserver(self, selector: #selector(chatResized(_:)),
                                           name: NSView.frameDidChangeNotification, object: chatView)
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
    settings.onChange = { [weak self] in self?.applyAppearance(); self?.render() }
    effect.addSubview(settings)
    settings.onPreviewVoice = { [weak self] engine, voice in self?.speaker.preview(engine: engine, voice: voice) }

    historyView.isHidden = true
    historyView.currentFileKey = { [weak self] in self?.assistant.fileKey ?? "" }
    historyView.onContinue = { [weak self] chat in
      self?.assistant.continueChat(chat)
      self?.showHistory(false)
    }
    historyView.onSeek = { [weak self] t in self?.player.seek(absoluteSecond: t) }
    historyView.onBack = { [weak self] in self?.showHistory(false) }
    effect.addSubview(historyView)

    effect.addSubview(chipBox)
    for (i, title) in ISAAssistant.chips.enumerated() {
      let chip = ISAChip(title: title)
      chip.onClick = { [weak self] in self?.chipClicked(i) }
      chips.append(chip)
      chipBox.addSubview(chip)
    }

    banner.isHidden = true
    banner.onAction = { [weak self] in
      if let url = self?.voiceError?.settingsURL { NSWorkspace.shared.open(url) }
    }
    banner.onClose = { [weak self] in self?.setVoiceError(nil) }
    effect.addSubview(banner)

    inputBack.wantsLayer = true
    inputBack.layer?.backgroundColor = NSColor(white: 1, alpha: 0.09).cgColor
    inputBack.layer?.borderWidth = 1
    inputBack.layer?.borderColor = NSColor(white: 1, alpha: 0.13).cgColor
    effect.addSubview(inputBack)
    input.isBordered = false
    input.drawsBackground = false
    input.focusRingType = .none
    input.textColor = .white
    setPlaceholder("Ask \(ISAAssistant.displayName)…")
    input.delegate = self
    input.usesSingleLineMode = false
    input.cell?.wraps = true
    input.cell?.isScrollable = false
    input.lineBreakMode = .byWordWrapping
    input.maximumNumberOfLines = 0
    effect.addSubview(input)
    frameButton.onClick = { [weak self] in self?.attachFrame.toggle() }
    micButton.onClick = { [weak self] in self?.micClicked() }
    sendButton.onClick = { [weak self] in self?.sendOrStop() }
    sendButton.tint = ISAControlBar.accentHot
    for b in [frameButton, micButton, sendButton] { effect.addSubview(b) }

    listener.onText = { [weak self] text in
      guard let self else { return }
      self.input.stringValue = text
      self.inputChanged()
    }
    listener.onLevel = { [weak self] level in
      guard let self, self.forcedOrbState == nil else { return }
      self.bigOrb.setLevel(level); self.headerOrb.setLevel(level)
    }
    listener.onSilence = { [weak self] in self?.finishListening(send: true) }
    listener.onSendSoon = { [weak self] left in self?.showSendSoon(left) }
    listener.onError = { [weak self] error in
      guard let self else { return }
      self.endListeningUI()
      self.input.stringValue = ""
      self.inputChanged()
      self.setVoiceError(error)
      self.errorUntil = CACurrentMediaTime() + 1.4
      self.updateOrb()
    }
    speaker.onSpeaking = { [weak self] on in self?.speakingChanged(on) }
    speaker.onLevel = { [weak self] level in
      guard let self, self.forcedOrbState == nil, !self.isListening else { return }
      self.bigOrb.setLevel(level); self.headerOrb.setLevel(level)
    }

    applyAppearance()
  }

  required init?(coder: NSCoder) { fatalError() }

  private let sceneColours = ISASceneColours()

  private var placeholderText = "Ask \(ISAAssistant.displayName)…"
  /// The question field's hint, bright enough to read over a light scene.
  private func setPlaceholder(_ text: String) {
    placeholderText = text
    input.placeholderAttributedString = NSAttributedString(string: text, attributes: [
      .foregroundColor: NSColor(white: 1, alpha: 0.55), .font: input.font ?? .systemFont(ofSize: round(13.5 * textScale))])
  }

  /// Text size inside the panel: the bar's scale times the Text size setting.
  private var textScale: CGFloat { scale * ISAAssistantSettings.textFactor }

  func skinChanged() {
    let base = ISATheme.character == nil ? NSColor(srgbRed: 0.05, green: 0.045, blue: 0.06, alpha: 1) : ISASkin.page
    tint.layer?.backgroundColor = base.withAlphaComponent(ISAAssistantSettings.tintAlpha).cgColor
    effect.layer?.borderColor = (ISATheme.character == nil ? NSColor(white: 1, alpha: 0.12) : ISABarPalette.mix(ISASkin.line, ISASkin.accent, 0.3)).cgColor
  }

  /// Background, panel size, text size and orb colours, applied live from the settings.
  func applyAppearance() {
    skinChanged()
    let theme = ISAAssistantOrb.Theme(rawValue: ISAAssistantSettings.orbTheme) ?? .isa
    bigOrb.theme = theme
    headerOrb.theme = theme
    bigOrb.glow = ISAAssistantOrb.glow(forSetting: ISAAssistantSettings.orbGlow)
    headerOrb.glow = bigOrb.glow
    if theme == .scene, window != nil, !closing {
      sceneColours.onColours = { [weak self] c in self?.bigOrb.setSceneColours(c); self?.headerOrb.setSceneColours(c) }
      sceneColours.start(player: player)
    } else {
      sceneColours.stop()
    }
    applyScale()
    place()
  }

  // MARK: Showing

  func show(in host: NSView) {
    host.addSubview(self, positioned: .above, relativeTo: nil)
    place()
    assistant.onChange = { [weak self] in self?.scheduleRender() }
    assistant.speaker = speaker
    assistant.refreshFile()
    lastFileKey = assistant.fileKey
    assistant.lookUpTMDBIfNeeded()
    assistant.prepareFrame()
    if !ISAAssistantSettings.enabled { showingSettings = true }
    updateMode()
    render()
    layoutSubtreeIfNeeded()
    timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.everySecond() }
    clickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] event in
      // A click outside the panel gives the keys back to the player (Space pauses again).
      guard let self, event.window === self.window else { return event }
      if !self.bounds.contains(self.convert(event.locationInWindow, from: nil)) {
        self.hadTextFocus = false
        if let fr = self.window?.firstResponder as? NSView, fr.isDescendant(of: self) {
          self.window?.makeFirstResponder(nil)
        }
      }
      return event
    }
    resignObserver = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
      guard let self else { return }
      self.hadTextFocus = (self.window?.firstResponder as? NSView)?.isDescendant(of: self) ?? false
    }
    applyAppearance()
    animateOpen()
    window?.makeFirstResponder(ISAAssistantSettings.enabled ? input : nil)
  }

  /// Point (in this view) where the sparkle button sits, for the reveal.
  private var revealOrigin: NSPoint {
    guard let p = bar.assistantButtonCenter(in: self) else { return NSPoint(x: bounds.maxX - 30, y: 0) }
    return p
  }

  private func revealPath(radius: CGFloat) -> CGPath {
    let o = convert(revealOrigin, to: effect)
    return CGPath(ellipseIn: CGRect(x: o.x - radius, y: o.y - radius, width: 2 * radius, height: 2 * radius), transform: nil)
  }

  private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  /// Opens out of the sparkle button, quickly: everything is already in its final place and fully
  /// visible underneath; these are only visual flourishes on top (a round reveal from the button, the
  /// orb springing up, the bar rising). Present within ~0.1 s, settled by ~0.3 s. A watchdog clears
  /// every flourish after 0.5 s so nothing can ever be left half-shown.
  private func animateOpen() {
    guard let layer, let effectLayer = effect.layer else { return }
    // Test only (launch argument): slow motion, to check the animation frame by frame.
    let slow = UserDefaults.standard.double(forKey: "isaAssistantSlowMotion")
    if slow > 1 { layer.speed = Float(1 / slow) }
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = 0
    fade.toValue = 1
    fade.duration = reduceMotion ? 0.15 : 0.12
    layer.add(fade, forKey: "isa.fade")
    guard !reduceMotion else { return }

    let o = convert(revealOrigin, to: effect)
    let far = [NSPoint(x: 0, y: 0), NSPoint(x: effect.bounds.maxX, y: 0), NSPoint(x: 0, y: effect.bounds.maxY),
               NSPoint(x: effect.bounds.maxX, y: effect.bounds.maxY)].map { hypot($0.x - o.x, $0.y - o.y) }.max() ?? 800
    let mask = CAShapeLayer()
    mask.path = revealPath(radius: far + 4)
    effectLayer.mask = mask
    let reveal = CABasicAnimation(keyPath: "path")
    reveal.fromValue = revealPath(radius: far * 0.18)
    reveal.toValue = mask.path
    reveal.duration = 0.26
    reveal.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 0.84, 0.3, 1)
    CATransaction.begin()
    CATransaction.setCompletionBlock { [weak self] in
      if self?.closing == false { self?.effect.layer?.mask = nil }
    }
    mask.add(reveal, forKey: "isa.reveal")
    CATransaction.commit()

    // The orb fades in at its calm resting brightness and settles from slightly smaller: no flash,
    // no overshoot.
    if !bigOrb.isHidden, let orbLayer = bigOrb.layer {
      orbLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
      orbLayer.position = CGPoint(x: bigOrb.frame.midX, y: bigOrb.frame.midY)
      let grow = CABasicAnimation(keyPath: "transform.scale")
      grow.fromValue = 0.9
      grow.toValue = 1
      grow.duration = 0.3
      grow.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.7, 0.3, 1)
      orbLayer.add(grow, forKey: "isa.grow")
      let fadeIn = CABasicAnimation(keyPath: "opacity")
      fadeIn.fromValue = 0
      fadeIn.toValue = 1
      fadeIn.duration = 0.3
      fadeIn.timingFunction = CAMediaTimingFunction(name: .easeOut)
      orbLayer.add(fadeIn, forKey: "isa.orbfade")
    }
    // The bar, suggestions and header rise a few points into place.
    let rising: [NSView] = [inputBack, input, frameButton, micButton, sendButton, chipBox, heading, watching,
                            newChatButton, clearButton, gearButton, closeButton, headerOrb, chatScroll, emptyLabel]
    for (i, v) in rising.enumerated() where !v.isHidden {
      guard let l = v.layer ?? { v.wantsLayer = true; return v.layer }() else { continue }
      let up = CABasicAnimation(keyPath: "transform.translation.y")
      up.fromValue = -6 * scale
      up.toValue = 0
      up.duration = 0.22
      up.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.25, 1)
      up.beginTime = l.convertTime(CACurrentMediaTime(), from: nil) + 0.02 + Double(min(i, 6)) * 0.008
      up.fillMode = .backwards
      l.add(up, forKey: "isa.rise")
    }
    // Watchdog: whatever happens (window hidden, run loop busy, layer replaced), end in the final state.
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5 * max(1, slow)) { [weak self] in self?.settle() }
  }

  /// Removes every opening flourish: the panel as it is meant to look.
  private func settle() {
    guard !closing else { return }
    effect.layer?.mask = nil
    layer?.opacity = 1
    var stack: [NSView] = [self]
    while let v = stack.popLast() {
      if let l = v.layer, let keys = l.animationKeys() {
        for k in keys where k.hasPrefix("isa.") && k != "isa.sources" { l.removeAnimation(forKey: k) }
      }
      stack.append(contentsOf: v.subviews)
    }
  }

  /// Test hook: what the panel looks like right now (for the quick-open check).
  var settledState: String {
    let l = layer?.presentation()
    return String(format: "opacity=%.2f mask=%d orbScale=%.2f inputAlpha=%.2f", l?.opacity ?? -1,
                  effect.layer?.mask == nil ? 0 : 1,
                  (bigOrb.layer?.presentation()?.value(forKeyPath: "transform.scale") as? CGFloat) ?? 1,
                  inputBack.layer?.presentation()?.opacity ?? -1)
  }

  func close() {
    closing = true
    sceneColours.stop()
    if isListening { listener.cancel(); endListeningUI() }
    speaker.stop()
    restoreDuckedVolume()
    if assistant.speaker === speaker { assistant.speaker = nil }
    timer?.invalidate()
    timer = nil
    if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
    clickMonitor = nil
    if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
    resignObserver = nil
    if assistant.onChange != nil { assistant.onChange = nil }
    if let fr = window?.firstResponder as? NSView, fr.isDescendant(of: self) { window?.makeFirstResponder(nil) }
    // Shrink back into the sparkle button, then go.
    guard let layer, let effectLayer = effect.layer, !reduceMotion, superview != nil else {
      removeFromSuperview(); return
    }
    let mask = CAShapeLayer()
    mask.path = revealPath(radius: 8)
    effectLayer.mask = mask
    let o = convert(revealOrigin, to: effect)
    let far = [NSPoint(x: 0, y: 0), NSPoint(x: effect.bounds.maxX, y: 0), NSPoint(x: 0, y: effect.bounds.maxY),
               NSPoint(x: effect.bounds.maxX, y: effect.bounds.maxY)].map { hypot($0.x - o.x, $0.y - o.y) }.max() ?? 800
    let shrink = CABasicAnimation(keyPath: "path")
    shrink.fromValue = revealPath(radius: far + 4)
    shrink.toValue = mask.path
    shrink.duration = 0.18
    shrink.timingFunction = CAMediaTimingFunction(controlPoints: 0.5, 0, 0.75, 0.4)
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = 1
    fade.toValue = 0
    fade.duration = 0.18
    fade.timingFunction = CAMediaTimingFunction(name: .easeIn)
    layer.opacity = 0
    CATransaction.begin()
    CATransaction.setCompletionBlock { [weak self] in self?.removeFromSuperview() }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.removeFromSuperview() }
    mask.add(shrink, forKey: "isa.unreveal")
    layer.add(fade, forKey: "isa.fadeout")
    CATransaction.commit()
  }

  /// Right side of the picture, from near the top down to just above the control bar.
  func place() {
    guard let host = superview, !closing else { return }
    let newScale = bar.scale
    if newScale != scale { scale = newScale; settings.scale = newScale; applyScale() }
    let s = scale
    let margin = round(14 * s)
    let floor = bar.frame.maxY + round(4 * s)
    let top = host.bounds.height - round(40 * s)
    let f = ISAAssistantSettings.panelWidthFactor
    let width = min(host.bounds.width - 2 * margin, min(round(400 * s * f), max(round(280 * f), host.bounds.width * 0.42 * f)))
    frame = NSRect(x: host.bounds.width - width - margin, y: floor, width: width, height: max(220, top - floor))
    needsLayout = true
  }

  private func applyScale() {
    let s = scale
    effect.layer?.cornerRadius = 16 * s
    heading.font = .systemFont(ofSize: round(15 * s), weight: .semibold)
    for b in [newChatButton, historyButton, clearButton, gearButton, closeButton, frameButton, micButton] { b.iconSize = round(14 * s) }
    historyView.scale = s
    historyView.textScale = textScale
    sendButton.iconSize = round(22 * s)
    watching.font = .systemFont(ofSize: round(12 * s))
    titleField.font = .systemFont(ofSize: round(12.5 * s))
    let t = textScale
    input.font = .systemFont(ofSize: round(13.5 * t))
    setPlaceholder(placeholderText)
    emptyLabel.font = .systemFont(ofSize: round(12 * t))
    chips.forEach { $0.scale = t }
    banner.scale = s
    render()
  }

  /// Height of the question field for its text: one line, growing to five.
  private func inputHeight(width: CGFloat) -> CGFloat {
    let line = ceil(input.font?.boundingRectForFont.height ?? 17)
    guard let cell = input.cell, !input.stringValue.isEmpty else { return line }
    let h = ceil(cell.cellSize(forBounds: NSRect(x: 0, y: 0, width: width, height: 10_000)).height)
    return min(max(line, h), line * 5)
  }

  override func layout() {
    super.layout()
    let s = scale
    effect.frame = bounds
    tint.frame = effect.bounds
    let w = bounds.width, h = bounds.height
    let pad = round(14 * s)
    // Header: orb (once there is a chat), name, buttons.
    let headerH = round(46 * s)
    let orbSize = round(22 * s)
    // The small orb sits in the header whenever the big one isn't showing (chat, History, Settings).
    let chatting = !assistant.messages.isEmpty || onOtherPage
    headerOrb.frame = NSRect(x: pad, y: h - headerH + (headerH - orbSize) / 2, width: orbSize, height: orbSize)
    headerOrb.isHidden = !chatting
    let headH = ceil(heading.intrinsicContentSize.height)
    let headX = chatting ? headerOrb.frame.maxX + round(8 * s) : pad
    heading.frame = NSRect(x: headX, y: h - headerH + (headerH - headH) / 2, width: 120 * s, height: headH)
    let b = round(28 * s)
    var x = w - pad - b + round(4 * s)
    for button in [closeButton, gearButton, clearButton, historyButton, newChatButton] where !button.isHidden {
      button.frame = NSRect(x: x, y: h - headerH + (headerH - b) / 2, width: b, height: b)
      x -= b + round(2 * s)
    }
    // Watching line.
    let lineH = round(20 * s)
    let lineY = h - headerH - lineH + round(4 * s)
    watching.frame = NSRect(x: pad, y: lineY, width: w - 2 * pad, height: lineH)
    titleField.frame = NSRect(x: pad, y: lineY - 2, width: w - 2 * pad, height: lineH + 4)

    // Input bar: frame · field · mic · send. The field grows upward for long questions.
    let ib = round(30 * s)
    let fieldX = pad + round(4 * s) + ib + round(4 * s)
    let fieldW = (w - pad - ib - round(4 * s) - ib) - fieldX - round(4 * s)
    let fieldH = inputHeight(width: fieldW)
    let minBar = round(38 * s)
    let inputH = max(minBar, fieldH + round(20 * s))
    let bottom = pad
    inputBack.frame = NSRect(x: pad, y: bottom, width: w - 2 * pad, height: inputH)
    inputBack.layer?.cornerRadius = min(round(19 * s), inputH / 2)
    let iy = bottom + (minBar - ib) / 2   // buttons stay on the bottom line
    frameButton.frame = NSRect(x: pad + round(4 * s), y: iy, width: ib, height: ib)
    sendButton.frame = NSRect(x: w - pad - ib - round(4 * s), y: iy, width: ib, height: ib)
    micButton.frame = NSRect(x: sendButton.frame.minX - ib, y: iy, width: ib, height: ib)
    input.frame = NSRect(x: fieldX, y: bottom + (inputH - fieldH) / 2, width: fieldW, height: fieldH)

    // Voice message just above the bar.
    var above = bottom + inputH + round(8 * s)
    if !banner.isHidden {
      let bh = banner.height(forWidth: w - 2 * pad)
      banner.frame = NSRect(x: pad, y: above, width: w - 2 * pad, height: bh)
      above += bh + round(8 * s)
    }

    // Suggestions: one row spanning exactly the input bar's width when all three fit (the spare
    // room shared out evenly), otherwise stacked full-width, one per line. "Previous chat" gets
    // its own full-width line on top. Recomputed on every layout (resize, full screen, settings).
    let t = textScale
    let chipH = round(26 * t)
    let gap = round(6 * s)
    let maxW = w - 2 * pad
    let need = chips.reduce(0) { $0 + $1.preferredWidth } + CGFloat(chips.count - 1) * gap
    var rows: [[ISAChip]] = need <= maxW ? [chips] : chips.map { [$0] }
    let boxH = CGFloat(rows.count) * chipH + CGFloat(max(0, rows.count - 1)) * gap
    chipBox.frame = NSRect(x: pad, y: above, width: maxW, height: boxH)
    for (r, row) in rows.enumerated() {
      let rowY = CGFloat(r) * (chipH + gap)   // chipBox is flipped: first row on top
      let natural = row.reduce(0) { $0 + $1.preferredWidth } + CGFloat(row.count - 1) * gap
      let extra = (maxW - natural) / CGFloat(row.count)
      var cx: CGFloat = 0
      for chip in row {
        let cw = row.count == 1 ? maxW : chip.preferredWidth + extra
        chip.frame = NSRect(x: round(cx), y: rowY, width: round(cw), height: chipH)
        cx += cw + gap
      }
    }
    if !chipBox.isHidden && boxH > 0 { above += boxH + round(8 * s) }

    let bodyTop = lineY - round(6 * s)
    let bodyBottom = bottom + inputH + round(6 * s) + (banner.isHidden ? 0 : banner.frame.height + round(8 * s))
    // Resizing the chat area (input field growing, banner, chips) keeps the reading position: the
    // newest line stays in view when following, otherwise the same text stays at the top.
    let keepY = chatScroll.contentView.bounds.origin.y
    programmaticScroll = true
    chatScroll.frame = NSRect(x: pad - round(4 * s), y: bodyBottom, width: w - 2 * pad + round(8 * s), height: max(40, bodyTop - bodyBottom))
    chatView.textContainerInset = NSSize(width: round(4 * s), height: round(6 * s))
    chatView.frame.size.width = chatScroll.contentSize.width
    if !onOtherPage, !chatScroll.isHidden {
      let clip = chatScroll.contentView
      let maxY = max(0, chatView.frame.height - clip.bounds.height)
      let y = followLatest ? maxY : min(keepY, maxY)
      if abs(clip.bounds.origin.y - y) > 0.5 { clip.scroll(to: NSPoint(x: 0, y: y)); chatScroll.reflectScrolledClipView(clip) }
    }
    programmaticScroll = false
    settings.frame = NSRect(x: 0, y: bottom, width: w, height: max(40, bodyTop - bottom))
    historyView.frame = NSRect(x: 0, y: bottom, width: w, height: max(40, bodyTop - bottom))

    // The big orb in the middle of an empty chat.
    let free = bodyTop - above
    let big = max(40, min(round(128 * s), (w - 2 * pad) * 0.46, free * 0.5))
    let midY = above + free / 2 + round(8 * s)
    bigOrb.frame = NSRect(x: (w - big) / 2, y: midY - big / 2, width: big, height: big)
    let labelW = w - 4 * pad
    let labelH = ceil(emptyLabel.sizeThatFits(NSSize(width: labelW, height: 200)).height)
    emptyLabel.frame = NSRect(x: 2 * pad, y: bigOrb.frame.minY - big * ISAAssistantOrb.haloFraction * 0.6 - labelH, width: labelW, height: labelH)
  }

  // MARK: Mode

  private func toggleSettings() {
    showingSettings.toggle()
    if !showingSettings && !ISAAssistantSettings.enabled { showingSettings = true }
    if showingSettings { showingHistory = false }
    updateMode()
  }

  func showSettings(_ on: Bool) {
    showingSettings = on
    if on { showingHistory = false }
    updateMode()
  }

  private func toggleHistory() { showHistory(!showingHistory) }

  func showHistory(_ on: Bool) {
    guard on != showingHistory || (on && showingSettings) else { return }
    showingHistory = on
    if on { showingSettings = false; historyView.reload() }
    // The same short push as inside the history.
    let push = CATransition()
    push.type = .push
    push.subtype = on ? .fromRight : .fromLeft
    push.duration = reduceMotion ? 0 : 0.22
    push.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.25, 1)
    effect.layer?.add(push, forKey: "isa.pagePush")
    updateMode()
    if on { window?.makeFirstResponder(historyView.searchField) }
  }

  private func updateMode() {
    gearButton.isOn = showingSettings
    historyButton.isOn = showingHistory
    settings.isHidden = !showingSettings
    historyView.isHidden = !showingHistory
    if showingSettings { settings.reload() }
    for v in [chatScroll, inputBack, input, frameButton, micButton, sendButton] as [NSView] { v.isHidden = onOtherPage }
    if onOtherPage { banner.isHidden = true } else { banner.isHidden = voiceError == nil }
    updateChips()
    updateEmpty()
    updateHeaderButtons()
    needsLayout = true
    if !onOtherPage { window?.makeFirstResponder(input) }
  }

  private func updateChips() {
    let fresh = assistant.messages.isEmpty
    let show = !onOtherPage && fresh && input.stringValue.isEmpty && !isListening && ISAAssistantSettings.enabled && voiceError == nil
    if chipBox.isHidden == show { chipBox.isHidden = !show; needsLayout = true }
  }

  /// No header button is ever shown dead: New chat works from every page (it leaves History or
  /// Settings for an empty chat); the trash only appears when there is a chat to clear.
  private func updateHeaderButtons() {
    let has = !assistant.messages.isEmpty
    newChatButton.isEnabled = true
    clearButton.isEnabled = true
    let hideTrash = !has || onOtherPage
    if clearButton.isHidden != hideTrash { clearButton.isHidden = hideTrash; needsLayout = true }
  }

  private func updateEmpty() {
    let empty = assistant.messages.isEmpty && !onOtherPage
    let wasHidden = bigOrb.isHidden
    bigOrb.isHidden = !empty
    emptyLabel.isHidden = !empty
    chatScroll.isHidden = empty || onOtherPage
    if wasHidden != bigOrb.isHidden { needsLayout = true }
    let p = ISAAssistantSettings.provider
    let old = emptyLabel.stringValue
    if !ISAAssistantSettings.enabled {
      emptyLabel.stringValue = "\(ISAAssistant.displayName) is off. Turn it on in settings."
    } else if !ISAAssistantKeychain.usable(ISAAssistantKeychain.account(for: p)) {
      emptyLabel.stringValue = "Add your \(p.displayName) key in settings to start."
    } else if isListening {
      emptyLabel.stringValue = "Listening…"
    } else {
      emptyLabel.stringValue = ""
    }
    if old != emptyLabel.stringValue { needsLayout = true }
  }

  /// Test hook: show a voice message as if it had happened.
  func showVoiceErrorForTest(_ error: ISAVoiceError) { setVoiceError(error) }

  private func setVoiceError(_ error: ISAVoiceError?) {
    voiceError = error
    banner.message = error?.localizedDescription ?? ""
    banner.actionTitle = error?.settingsURL == nil ? nil : "Open Settings"
    banner.isHidden = error == nil || onOtherPage
    updateChips()
    needsLayout = true
    if case .nothingHeard? = error {
      // A gentle note: it goes away by itself.
      DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
        if case .nothingHeard? = self?.voiceError { self?.setVoiceError(nil) }
      }
    }
  }

  // MARK: Actions

  private func newChat() {
    speaker.stop()
    if isListening { listener.cancel(); endListeningUI() }
    assistant.newChat()
    if showingSettings { showSettings(false) }
    if showingHistory { showHistory(false) }
    window?.makeFirstResponder(input)
  }

  private func clearChat() {
    speaker.stop()
    if isListening { listener.cancel(); endListeningUI() }
    assistant.clear()
    input.stringValue = ""
    inputChanged()
    if showingSettings { showSettings(false) }
    window?.makeFirstResponder(input)
  }

  private func chipClicked(_ i: Int) {
    speaker.stop()
    assistant.ask(ISAAssistant.chips[i], attachFrame: i <= 1 || attachFrame)
  }

  /// The send button: ask, or stop an answer in progress.
  private func sendOrStop() {
    if isListening { finishListening(send: true); return }
    if assistant.isBusy && input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { assistant.stop(); return }
    send()
  }

  /// Return: ask. Never stops an answer (pressing Return twice must not cancel the first question).
  private func send() {
    let q = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !q.isEmpty else { return }
    if assistant.isBusy { assistant.stop() }   // a new question replaces the one still answering
    input.stringValue = ""
    inputChanged()
    speaker.stop()
    setVoiceError(nil)
    assistant.ask(q, attachFrame: attachFrame)
    attachFrame = false
  }

  func ask(_ q: String) {
    assistant.ask(q, attachFrame: attachFrame)
  }

  @objc private func editTitle() {
    titleField.stringValue = ISAAssistantSettings.titleOverride(for: assistant.fileKey) ?? assistant.name.display
    titleBeforeEdit = titleField.stringValue
    titleField.isHidden = false
    watching.isHidden = true
    window?.makeFirstResponder(titleField)
  }

  private var titleBeforeEdit = ""
  private var endingTitleEdit = false

  /// Back to plain text: Return saves, Esc cancels, clicking elsewhere saves a real change.
  private func endTitleEdit(save: Bool, focusInput: Bool = true) {
    guard !titleField.isHidden, !endingTitleEdit else { return }
    endingTitleEdit = true
    defer { endingTitleEdit = false }
    let value = titleField.stringValue.trimmingCharacters(in: .whitespaces)
    if save, value != titleBeforeEdit { assistant.setTitle(value) }
    titleField.isHidden = true
    watching.isHidden = false
    if focusInput { window?.makeFirstResponder(input) }
    updateWatching()
  }

  func controlTextDidEndEditing(_ obj: Notification) {
    if (obj.object as? NSTextField) === titleField { endTitleEdit(save: true, focusInput: false) }
  }

  private var lastInputHeight: CGFloat = 0
  private func inputChanged() {
    updateChips()
    updateSend()
    let h = inputHeight(width: input.frame.width)
    if h != lastInputHeight { lastInputHeight = h; needsLayout = true }
  }

  func controlTextDidChange(_ obj: Notification) {
    if (obj.object as? NSTextField) === input { inputChanged() }
  }

  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    if control === titleField {
      if selector == #selector(insertNewline(_:)) { endTitleEdit(save: true); return true }
      if selector == #selector(cancelOperation(_:)) { endTitleEdit(save: false); return true }
      return false
    }
    if control === input {
      if selector == #selector(insertNewline(_:)) {
        if NSApp.currentEvent?.modifierFlags.contains(.shift) == true {
          textView.insertNewlineIgnoringFieldEditor(nil)
          inputChanged()
        } else {
          if isListening { finishListening(send: true) } else { send() }
        }
        return true
      }
      if selector == #selector(insertLineBreak(_:)) || selector == #selector(insertNewlineIgnoringFieldEditor(_:)) {
        textView.insertNewlineIgnoringFieldEditor(nil)
        inputChanged()
        return true
      }
      if selector == #selector(cancelOperation(_:)) {
        if isListening { listener.cancel(); endListeningUI(); input.stringValue = ""; inputChanged(); return true }
        if speaking { speaker.stop(); return true }
        if assistant.isBusy { assistant.stop(); return true }
        if input.stringValue.isEmpty { bar.closeAssistant() } else { input.stringValue = ""; inputChanged() }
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
      case "seek":
        if let t = Double(url.lastPathComponent) { player.seek(absoluteSecond: t) }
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
    startListening()
  }

  private func micClicked() {
    if isListening { finishListening(send: true) } else { startListening() }
  }

  /// Listens until a short pause after speech (or a click on the mic/orb), then asks.
  func startListening(hold: Bool = false) {
    guard !isListening, ISAAssistantSettings.enabled else { return }
    if showingSettings { showSettings(false) }
    if showingHistory { showHistory(false) }
    speaker.stop()
    restoreDuckedVolume()
    setVoiceError(nil)
    isListening = true
    input.stringValue = ""
    setPlaceholder("Listening…")
    micButton.isOn = true
    micButton.symbol = "mic.fill"
    micButton.tint = ISAControlBar.accentHot
    // Turn the film down while listening (restored exactly afterwards).
    if !player.mpv.getFlag(MPVOption.Audio.mute) {
      let v = player.mpv.getDouble(MPVOption.Audio.volume)
      savedVolume = v
      player.mpv.setDouble(MPVOption.Audio.volume, v * 0.2)
    }
    listener.start()
    inputChanged()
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
      self.inputChanged()
      let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
      guard send else { self.render(); return }
      guard !q.isEmpty else { self.setVoiceError(.nothingHeard); self.render(); return }
      // The frame is taken at the moment of asking by a separate reader, so the film plays on.
      _ = wasPlaying
      self.assistant.ask(q, attachFrame: self.attachFrame, spoken: true)
      self.attachFrame = false
    }
  }

  private func endListeningUI() {
    isListening = false
    setPlaceholder("Ask \(ISAAssistant.displayName)…")
    micButton.isOn = false
    micButton.symbol = "mic"
    micButton.tint = .white
    sendButton.tint = ISAControlBar.accentHot
    if let v = savedVolume { player.mpv.setDouble(MPVOption.Audio.volume, v) }
    savedVolume = nil
    bigOrb.setLevel(0); headerOrb.setLevel(0)
    updateEmpty()
    updateChips()
    updateOrb()
  }

  /// Isa started or stopped speaking: the film goes down to a third while she talks, then back.
  private func speakingChanged(_ on: Bool) {
    speaking = on
    if on {
      if duckedVolume == nil, savedVolume == nil, !player.mpv.getFlag(MPVOption.Audio.mute) {
        let v = player.mpv.getDouble(MPVOption.Audio.volume)
        duckedVolume = v
        player.mpv.setDouble(MPVOption.Audio.volume, v * 0.33)
      }
    } else {
      restoreDuckedVolume()
      bigOrb.setLevel(0); headerOrb.setLevel(0)
    }
    updateOrb()
  }

  private func restoreDuckedVolume() {
    guard let v = duckedVolume else { return }
    duckedVolume = nil
    player.mpv.setDouble(MPVOption.Audio.volume, v)
  }

  /// The last second of the pause before a dictated question is sent: the send button lights up
  /// and the orb settles, so the moment is predictable. `nil`: speech resumed.
  private func showSendSoon(_ left: Double?) {
    guard isListening else { return }
    if let left {
      sendButton.alphaValue = 1
      sendButton.tint = ISAControlBar.accentHot.blended(withFraction: CGFloat(left), of: .white) ?? ISAControlBar.accentHot
      if forcedOrbState == nil { bigOrb.setLevel(Float(left) * 0.15); headerOrb.setLevel(Float(left) * 0.15) }
    } else {
      sendButton.tint = ISAControlBar.accentHot
    }
  }

  func stopSpeakingIfNeeded() -> Bool {
    guard speaking else { return false }
    speaker.stop()
    return true
  }

  private func updateOrb() {
    var state: ISAAssistantOrb.State = .idle
    let errors = assistant.messages.filter { $0.error != nil }.count
    if errors > lastErrorCount { errorUntil = CACurrentMediaTime() + 1.4 }
    lastErrorCount = errors
    if let forcedOrbState { state = forcedOrbState }
    else if isListening { state = .listening }
    else if assistant.isBusy {
      state = (assistant.messages.last?.text.isEmpty ?? true) ? .thinking : .answering
    } else if speaking { state = .answering }
    else if CACurrentMediaTime() < errorUntil { state = .error }
    bigOrb.state = state
    headerOrb.state = state
  }

  // MARK: Rendering

  private func everySecond() {
    updateWatching()
    // Another file opened in this window: show its chat.
    assistant.refreshFile()
    if assistant.fileKey != lastFileKey {
      lastFileKey = assistant.fileKey
      assistant.lookUpTMDBIfNeeded()
      render()
    }
    // Paused on a new spot: draw that frame now, so a question about it doesn't wait.
    if player.info.state == .paused, let pos = player.info.videoPosition?.second, pos != preparedAt {
      preparedAt = pos
      assistant.prepareFrame()
    }
  }

  private func updateWatching() {
    let p = bar.mainWindow.player
    let pos = VideoTime(p.info.videoPosition?.second ?? 0).stringRepresentation
    let n = assistant.name
    var title = n.panelDisplay
    if let t = assistant.tmdb, ISAAssistantSettings.titleOverride(for: assistant.fileKey) == nil {
      // A series' first-air year isn't the episode's year: "Suits · S4 E4".
      if let season = n.season, let e = n.episode { title = "\(t.title) · S\(season) E\(e)" }
      else { title = t.title + (t.year.map { " (\($0))" } ?? "") }
    }
    if p.info.currentURL == nil { title = "No video open" }
    let s = scale
    let text = NSMutableAttributedString(string: title, attributes: [
      .font: NSFont.systemFont(ofSize: round(12 * s), weight: .medium), .foregroundColor: NSColor(white: 1, alpha: 0.7)])
    if p.info.currentURL != nil {
      text.append(NSAttributedString(string: "  ·  \(pos)", attributes: [
        .font: NSFont.monospacedDigitSystemFont(ofSize: round(12 * s), weight: .regular), .foregroundColor: NSColor(white: 1, alpha: 0.4)]))
    }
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
    let busy = assistant.isBusy && input.stringValue.isEmpty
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
    updateHeaderButtons()
    needsLayout = true
    guard !onOtherPage else { return }
    // A new question: show it and follow the answer as it streams.
    let count = assistant.messages.count
    if count > renderedCount, assistant.messages.last(where: { $0.role == .user }) === assistant.messages.dropLast().last {
      followLatest = true
    }
    if count < renderedCount { followLatest = true }
    renderedCount = count
    let clip = chatScroll.contentView
    let scrollY = clip.bounds.origin.y
    let width = max(100, chatScroll.contentSize.width - 2 * chatView.textContainerInset.width - 10)
    defer { renderedChatText = chatView.string }
    // Replacing the text and resizing must never move what he is reading: the offset is restored
    // exactly, unless he is following the newest message.
    programmaticScroll = true
    defer { programmaticScroll = false }
    chatView.textStorage?.setAttributedString(ISAAssistantChatRenderer(scale: textScale, width: width)
      .render(assistant.messages))
    chatView.sizeToFit()
    if followLatest && !keepScroll {
      chatView.scrollToEndOfDocument(nil)
    } else {
      let maxY = max(0, chatView.frame.height - clip.bounds.height)
      clip.scroll(to: NSPoint(x: 0, y: min(scrollY, maxY)))
      chatScroll.reflectScrolledClipView(clip)
    }
  }

  /// He scrolled: reading something earlier stops following the answer; back at the bottom resumes.
  @objc private func chatScrolled(_ note: Notification) {
    guard !programmaticScroll else { return }
    let clip = chatScroll.contentView
    followLatest = clip.bounds.maxY >= chatView.frame.height - 24
  }

  @objc private func chatResized(_ note: Notification) {
    guard followLatest, !onOtherPage, !programmaticScroll else { return }
    let clip = chatScroll.contentView
    let maxY = max(0, chatView.frame.height - clip.bounds.height)
    guard abs(clip.bounds.origin.y - maxY) > 0.5 else { return }
    programmaticScroll = true
    clip.scroll(to: NSPoint(x: 0, y: maxY)); chatScroll.reflectScrolledClipView(clip)
    programmaticScroll = false
  }

  /// Test hook: scroll offset of the chat and whether it follows the newest message.
  var chatScrollState: (offset: CGFloat, max: CGFloat, following: Bool) {
    let clip = chatScroll.contentView
    return (clip.bounds.origin.y, max(0, chatView.frame.height - clip.bounds.height), followLatest)
  }

  /// Test hook: the "watching" line as drawn.
  var watchingTitle: String { watching.attributedTitle.string }

  /// Test hook: header buttons as shown (name: hidden/enabled), and the small orb.
  var headerState: String {
    let named: [(String, ISAPanelIconButton)] = [("new", newChatButton), ("history", historyButton), ("trash", clearButton),
                                                 ("gear", gearButton), ("close", closeButton)]
    return named.map { "\($0.0)=\($0.1.isHidden ? "hidden" : $0.1.isEnabled ? "on" : "DEAD")" }.joined(separator: " ")
      + " orb=\(headerOrb.isHidden ? "hidden" : "shown") page=\(showingSettings ? "settings" : showingHistory ? "history" : "chat")"
  }

  /// Test hook: a real scroll-wheel event on the chat (positive = up, in pixels).
  func wheel(_ dy: CGFloat) {
    guard let cg = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: Int32(dy), wheel2: 0, wheel3: 0),
          let e = NSEvent(cgEvent: cg) else { return }
    chatScroll.scrollWheel(with: e)
  }

  /// Test hook: click a header button by name.
  func clickHeader(_ name: String) {
    switch name {
    case "new": newChatButton.onClick?()
    case "history": historyButton.onClick?()
    case "trash": clearButton.onClick?()
    case "gear": gearButton.onClick?()
    default: break
    }
  }

  /// Test hook: scroll the chat like a trackpad would (lines up, negative = down).
  func testScroll(by dy: CGFloat) {
    let clip = chatScroll.contentView
    let maxY = max(0, chatView.frame.height - clip.bounds.height)
    clip.scroll(to: NSPoint(x: 0, y: min(maxY, max(0, clip.bounds.origin.y - dy))))
    chatScroll.reflectScrolledClipView(clip)
  }

  // Clicks and scrolls inside the panel stay inside it.
  override func mouseDown(with event: NSEvent) {}
  override func rightMouseDown(with event: NSEvent) {}
  override func scrollWheel(with event: NSEvent) {}
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }
}

// MARK: - Voice message

/// One line under the chat about the microphone, with a button to the right System Settings page.
final class ISAVoiceBanner: NSView {
  var message = "" { didSet { label.stringValue = message; needsLayout = true } }
  var actionTitle: String? { didSet { button.isHidden = actionTitle == nil; update() } }
  var scale: CGFloat = 1 { didSet { update() } }
  var onAction: (() -> Void)?
  var onClose: (() -> Void)?
  private let icon = NSImageView()
  private let label = NSTextField(wrappingLabelWithString: "")
  private let button = NSButton(title: "", target: nil, action: nil)
  private let close = ISAPanelIconButton(symbol: "xmark", tip: "Dismiss")

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.backgroundColor = NSColor(srgbRed: 1, green: 0.45, blue: 0.35, alpha: 0.12).cgColor
    layer?.borderWidth = 1
    layer?.borderColor = NSColor(srgbRed: 1, green: 0.5, blue: 0.4, alpha: 0.25).cgColor
    icon.image = NSImage(systemSymbolName: "mic.slash", accessibilityDescription: nil)
    icon.contentTintColor = NSColor(srgbRed: 1, green: 0.62, blue: 0.52, alpha: 1)
    label.textColor = NSColor(white: 1, alpha: 0.85)
    label.isSelectable = false
    button.isBordered = false
    button.wantsLayer = true
    button.layer?.backgroundColor = NSColor(white: 1, alpha: 0.16).cgColor
    button.isHidden = true
    button.target = self
    button.action = #selector(act)
    close.onClick = { [weak self] in self?.onClose?() }
    for v in [icon, label, button, close] as [NSView] { addSubview(v) }
    update()
  }

  required init?(coder: NSCoder) { fatalError() }

  @objc private func act() { onAction?() }

  private func update() {
    label.font = .systemFont(ofSize: round(11.5 * scale))
    button.attributedTitle = NSAttributedString(string: actionTitle ?? "", attributes: [
      .font: NSFont.systemFont(ofSize: round(11.5 * scale), weight: .semibold), .foregroundColor: NSColor.white])
    close.iconSize = round(9 * scale)
    icon.symbolConfiguration = .init(pointSize: round(12 * scale), weight: .medium)
    needsLayout = true
  }

  private var textX: CGFloat { round(32 * scale) }
  private var textRight: CGFloat { round(26 * scale) }

  func height(forWidth w: CGFloat) -> CGFloat {
    let tw = w - textX - textRight
    let th = ceil(label.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: tw, height: 400)).height ?? 16)
    let bh: CGFloat = button.isHidden ? 0 : ceil(button.intrinsicContentSize.height) + round(14 * scale)
    return th + bh + round(16 * scale)
  }

  override func layout() {
    super.layout()
    let s = scale
    layer?.cornerRadius = round(10 * s)
    let tw = bounds.width - textX - textRight
    let th = ceil(label.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: tw, height: 400)).height ?? 16)
    label.frame = NSRect(x: textX, y: bounds.height - round(8 * s) - th, width: tw, height: th)
    let isz = icon.intrinsicContentSize
    icon.frame = NSRect(x: round(10 * s), y: label.frame.maxY - isz.height - 1, width: isz.width, height: isz.height)
    let cb = round(20 * s)
    close.frame = NSRect(x: bounds.width - cb - round(4 * s), y: bounds.height - cb - round(4 * s), width: cb, height: cb)
    if !button.isHidden {
      let bs = button.intrinsicContentSize
      let bh = bs.height + round(6 * s)
      button.frame = NSRect(x: textX, y: round(8 * s), width: bs.width + round(20 * s), height: bh)
      button.layer?.cornerRadius = bh / 2
    }
  }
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
    label.alignment = .center
    label.lineBreakMode = .byTruncatingTail
    addSubview(label)
    setAccessibilityRole(.button)
    setAccessibilityLabel(title)
    update()
  }

  required init?(coder: NSCoder) { fatalError() }

  var preferredWidth: CGFloat { ceil(label.intrinsicContentSize.width) + round(18 * scale) }

  private func update() {
    label.stringValue = title
    label.font = .systemFont(ofSize: round(11.5 * scale))
    label.textColor = NSColor(white: 1, alpha: hovering ? 0.95 : 0.66)
    layer?.backgroundColor = NSColor(white: 1, alpha: hovering ? 0.12 : 0.05).cgColor
    layer?.borderColor = NSColor(white: 1, alpha: 0.10).cgColor
    needsLayout = true
  }

  override func layout() {
    super.layout()
    layer?.cornerRadius = bounds.height / 2
    let h = ceil(label.intrinsicContentSize.height)
    label.frame = NSRect(x: round(9 * scale), y: (bounds.height - h) / 2, width: bounds.width - round(18 * scale), height: h)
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
  /// An old chat from the history: no "Search deeper".
  var readOnly = false
  /// Frame times jump the video (only when that video is the one open).
  var seekable = true

  init(scale: CGFloat, width: CGFloat) { self.scale = scale; self.width = width }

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
      out.append(text("\n", font: meta, color: .clear, alignment: .right, spacing: 4))
      var extra: [NSAttributedString.Key: Any] = [:]
      if seekable, let ft = m.frameTime { extra[.link] = URL(string: "isa-action://seek/\(ft)")! }
      out.append(text(t, font: meta, color: NSColor(white: 1, alpha: seekable ? 0.55 : 0.38), alignment: .right, spacing: 4, extra: extra))
      out.append(text("\n", font: meta, color: .clear, alignment: .right, spacing: 4))
    }
    let q = m.deep ? m.text + "  ·  deeper" : m.text
    out.append(text(q + "\n", font: .systemFont(ofSize: round(13.5 * scale), weight: .semibold),
                    color: .white, alignment: .right, spacing: 4))
    if let note = m.note {
      out.append(text(note + "\n", font: small, color: NSColor(white: 1, alpha: 0.5), alignment: .right))
    }
  }

  // What Isa did is never written into the chat: while working the orb and a short status show it,
  // then only her own reply remains.
  private func renderAssistant(_ m: ISAAssistantMessage, index: Int, into out: NSMutableAttributedString) {
    if !m.text.isEmpty {
      // Numbered citation marks ("[1]") mean nothing in the chat: the sources have their own row.
      let shown = m.text.replacingOccurrences(of: #"\s?\[\d{1,2}(?:[,–-]\s?\d{1,2})*\]"#, with: "", options: .regularExpression)
      out.append(ISAMarkdown.render(shown.trimmingCharacters(in: .whitespacesAndNewlines), font: body,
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
    // Only when the answer really used the web (links to show); never an empty row.
    // Gemini's search suggestions count too: Google asks that they are shown with a searched answer.
    let hasSources = !m.sources.isEmpty || !m.suggestions.isEmpty || (m.lookup?.pages.isEmpty == false && m.note?.contains("image search found") == true)
    let line = NSMutableAttributedString()
    let para = paragraph(spacing: 2)
    para.tabStops = [NSTextTab(textAlignment: .right, location: width)]
    let quiet = NSColor(white: 1, alpha: 0.42)
    func action(_ title: String, _ url: String) -> NSAttributedString {
      NSAttributedString(string: title, attributes: [.font: meta, .foregroundColor: NSColor(white: 1, alpha: 0.6),
                                                     .link: URL(string: url)!, .paragraphStyle: para])
    }
    if hasSources { line.append(action("Sources " + (m.sourcesOpen ? "▾" : "▸"), "isa-action://sources/\(index)")) }
    if !readOnly, !m.deep, !m.text.isEmpty, m.error == nil {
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
      let s = NSMutableAttributedString(string: "Google Search  ", attributes: [.font: small, .foregroundColor: NSColor(white: 1, alpha: 0.4), .paragraphStyle: para])
      for (i, q) in m.suggestions.enumerated() {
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
  var isEnabled = true { didSet { alphaValue = isEnabled ? 1 : 0.3; setAccessibilityEnabled(isEnabled) } }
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
    guard isEnabled else { return }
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
