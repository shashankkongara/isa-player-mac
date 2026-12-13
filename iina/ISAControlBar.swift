//
//  ISAControlBar.swift
//  ISA Player
//
//  The on-screen playback controls: one bar over the bottom of the picture.
//
//      0:42:10  ━━━━━━━━━━━●────────────────────────────────  -1:31:05
//      ▶  ↺10  ↻10  🔊━━          Film title            ♪  CC  ▭  ≡  ⚙  ⛶
//
//  Moving the mouse along the seek bar shows a large picture of that moment (ISAPreviews); a
//  click jumps there. Every size is worked out from the window's width, so the bar is compact in
//  a small window and large full screen on a big monitor, and follows the window between screens.
//
//  `defaults write <bundle id> isaModernControls -bool NO` brings back IINA's floating panel.
//

import Cocoa

// MARK: - Button

final class ISABarButton: NSControl {
  var symbols: [String] = [] { didSet { needsDisplay = true } }
  /// Icon height in points (set by the bar for the current scale).
  var iconSize: CGFloat = 20 { didSet { needsDisplay = true } }
  var isOn = false { didSet { needsDisplay = true } }
  private var hovering = false { didSet { needsDisplay = true } }
  private var pressed = false { didSet { needsDisplay = true } }

  init(symbols: [String], tag: Int = 0, toolTip: String) {
    super.init(frame: .zero)
    self.symbols = symbols
    self.tag = tag
    self.toolTip = toolTip
    setAccessibilityLabel(toolTip)
    setAccessibilityRole(.button)
  }

  required init?(coder: NSCoder) { fatalError() }

  override func updateTrackingAreas() {
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                   owner: self, userInfo: nil))
  }

  override func mouseEntered(with event: NSEvent) { hovering = true }
  override func mouseExited(with event: NSEvent) { hovering = false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    pressed = true
    // Follow the mouse until it is released; act only when released inside the button.
    while let e = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
      let inside = bounds.contains(convert(e.locationInWindow, from: nil))
      if e.type == .leftMouseUp {
        pressed = false
        if inside { sendAction(action, to: target) }
        break
      }
      pressed = inside
    }
  }

  override func draw(_ dirtyRect: NSRect) {
    let size = iconSize * (hovering && !pressed ? 1.16 : 1)
    let config = NSImage.SymbolConfiguration(pointSize: size, weight: .semibold)
    guard let image = NSImage.sf(symbols, withConfiguration: config) else { return }
    let s = image.size
    let rect = NSRect(x: (bounds.width - s.width) / 2, y: (bounds.height - s.height) / 2, width: s.width, height: s.height)
    let alpha: CGFloat = pressed ? 0.6 : (hovering || isOn ? 1 : 0.88)
    // Tint the template symbol white.
    let tinted = NSImage(size: s, flipped: false) { r in
      image.draw(in: r)
      NSColor.white.set()
      r.fill(using: .sourceAtop)
      return true
    }
    tinted.draw(in: rect, from: .zero, operation: .sourceOver, fraction: alpha)
  }
}

// MARK: - Slider (seek bar and volume)

final class ISABarSlider: NSView {
  /// 0...1
  var value: Double = 0 { didSet { if value != oldValue { needsDisplay = true } } }
  /// Second, lighter fill (how much is buffered). 0...1
  var secondary: Double = 0 { didSet { if secondary != oldValue { needsDisplay = true } } }
  /// Tick marks (chapters), 0...1.
  var marks: [Double] = [] { didSet { needsDisplay = true } }
  var trackHeight: CGFloat = 4 { didSet { needsDisplay = true } }
  /// The track thickens and shows a knob under the mouse.
  var growsOnHover = true
  private(set) var hoverFraction: Double? { didSet { needsDisplay = true } }
  private(set) var isDragging = false

  /// Mouse over the bar (fraction) or gone (nil).
  var onHover: ((Double?) -> Void)?
  /// While dragging.
  var onDrag: ((Double) -> Void)?
  /// Click, or the end of a drag.
  var onCommit: ((Double) -> Void)?

  private let inset: CGFloat = 1

  func fraction(atWindowPoint p: NSPoint) -> Double {
    let x = convert(p, from: nil).x
    return Double(min(1, max(0, (x - inset) / max(1, bounds.width - 2 * inset))))
  }

  func xInWindow(for fraction: Double) -> CGFloat {
    convert(NSPoint(x: inset + CGFloat(fraction) * (bounds.width - 2 * inset), y: 0), to: nil).x
  }

  override func updateTrackingAreas() {
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                                   owner: self, userInfo: nil))
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseEntered(with event: NSEvent) { hover(event) }
  override func mouseMoved(with event: NSEvent) { hover(event) }
  override func mouseExited(with event: NSEvent) {
    guard !isDragging else { return }
    hoverFraction = nil
    onHover?(nil)
  }

  private func hover(_ event: NSEvent) {
    guard !isDragging else { return }
    let f = fraction(atWindowPoint: event.locationInWindow)
    hoverFraction = f
    onHover?(f)
  }

  override func mouseDown(with event: NSEvent) {
    isDragging = true
    var f = fraction(atWindowPoint: event.locationInWindow)
    hoverFraction = f
    onDrag?(f)
    while let e = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
      f = fraction(atWindowPoint: e.locationInWindow)
      hoverFraction = f
      if e.type == .leftMouseUp { break }
      onDrag?(f)
    }
    isDragging = false
    onCommit?(f)
    // The mouse may have been released outside the bar.
    if let w = window, !bounds.contains(convert(w.mouseLocationOutsideOfEventStream, from: nil)) {
      hoverFraction = nil
      onHover?(nil)
    }
  }

  override func scrollWheel(with event: NSEvent) {
    // Left to the window (seek / volume by scrolling, as set in Settings).
    nextResponder?.scrollWheel(with: event)
  }

  override func draw(_ dirtyRect: NSRect) {
    let active = growsOnHover && (hoverFraction != nil || isDragging)
    let h = active ? trackHeight * 1.75 : trackHeight
    let track = NSRect(x: inset, y: (bounds.height - h) / 2, width: bounds.width - 2 * inset, height: h)
    let radius = h / 2
    func bar(_ fraction: Double, _ color: NSColor) {
      guard fraction > 0 else { return }
      var r = track
      r.size.width = max(h, track.width * CGFloat(min(1, fraction)))
      color.setFill()
      NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill()
    }
    bar(1, NSColor(white: 1, alpha: 0.28))
    bar(secondary, NSColor(white: 1, alpha: 0.30))
    if growsOnHover, let hf = hoverFraction, !isDragging, hf > value { bar(hf, NSColor(white: 1, alpha: 0.25)) }
    let shown = isDragging ? (hoverFraction ?? value) : value
    bar(shown, ISAControlBar.accent)

    if !marks.isEmpty {
      NSColor(white: 0, alpha: 0.55).setFill()
      for m in marks where m > 0.002 && m < 0.998 {
        NSRect(x: track.minX + track.width * CGFloat(m) - 1, y: track.minY, width: 2, height: track.height).fill()
      }
    }
    // Knob: always for the volume slider, on hover for the seek bar.
    if active || !growsOnHover {
      let d = growsOnHover ? h * 2.3 : trackHeight * 3
      let x = track.minX + track.width * CGFloat(min(1, max(0, shown)))
      let knob = NSRect(x: min(max(x - d / 2, 0), bounds.width - d), y: (bounds.height - d) / 2, width: d, height: d)
      NSGraphicsContext.saveGraphicsState()
      let shadow = NSShadow()
      shadow.shadowColor = NSColor(white: 0, alpha: 0.5)
      shadow.shadowBlurRadius = 3
      shadow.set()
      (growsOnHover ? ISAControlBar.accent : NSColor.white).setFill()
      NSBezierPath(ovalIn: knob).fill()
      NSGraphicsContext.restoreGraphicsState()
    }
  }
}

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
  /// Played part of the seek bar and its knob.
  static let accent = NSColor(srgbRed: 1.0, green: 0.42, blue: 0.21, alpha: 1)

  unowned let mainWindow: MainWindowController
  private var player: PlayerCore { mainWindow.player }

  let seekBar = ISABarSlider()
  private let elapsedLabel = NSTextField(labelWithString: "0:00")
  private let remainingLabel = NSTextField(labelWithString: "0:00")
  private let titleLabel = NSTextField(labelWithString: "")
  private let gradient = CAGradientLayer()
  let previewView = ISASeekPreviewView(frame: .zero)

  private let playButton = ISABarButton(symbols: ["play.fill"], toolTip: "Play / Pause (Space)")
  private let backButton = ISABarButton(symbols: ["gobackward.10", "gobackward"], toolTip: "Back 10 seconds")
  private let forwardButton = ISABarButton(symbols: ["goforward.10", "goforward"], toolTip: "Forward 10 seconds")
  private let muteButton = ISABarButton(symbols: ["speaker.wave.2.fill"], toolTip: "Mute (M)")
  private let volumeSlider = ISABarSlider()
  private let audioButton = ISABarButton(symbols: ["waveform.circle", "speaker.wave.2"],
                                         tag: Preference.ToolBarButton.audioTrack.rawValue, toolTip: "Audio track (A)")
  private let subButton = ISABarButton(symbols: ["captions.bubble"],
                                       tag: Preference.ToolBarButton.subTrack.rawValue, toolTip: "Subtitles (V)")
  private let barsButton = ISABarButton(symbols: ["rectangle.expand.vertical", "arrow.up.and.down.square"],
                                        tag: Preference.ToolBarButton.blackBars.rawValue, toolTip: "Remove black bars (B)")
  private let speedButton = ISABarButton(symbols: ["gauge.with.dots.needle.67percent", "speedometer"], toolTip: "Playback speed")
  private let playlistButton = ISABarButton(symbols: ["list.bullet"],
                                            tag: Preference.ToolBarButton.playlist.rawValue, toolTip: "Playlist")
  private let settingsButton = ISABarButton(symbols: ["slider.horizontal.3"],
                                            tag: Preference.ToolBarButton.settings.rawValue, toolTip: "Video, audio and subtitle settings")
  private let fullScreenButton = ISABarButton(symbols: ["arrow.up.left.and.arrow.down.right"],
                                              tag: Preference.ToolBarButton.fullScreen.rawValue, toolTip: "Full screen (F)")

  private(set) var scale: CGFloat = 1
  private var hoverFraction: Double?
  private var showRemaining = UserDefaults.standard.object(forKey: "isaShowRemainingTime") as? Bool ?? true

  /// Height for a window `width` points wide.
  static func scale(forWidth width: CGFloat) -> CGFloat { min(2.0, max(0.8, width / 1150)) }
  static func height(forWidth width: CGFloat) -> CGFloat { round(92 * scale(forWidth: width)) }

  init(mainWindow: MainWindowController) {
    self.mainWindow = mainWindow
    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    gradient.colors = [NSColor(white: 0, alpha: 0.78).cgColor, NSColor(white: 0, alpha: 0.45).cgColor, NSColor(white: 0, alpha: 0).cgColor]
    gradient.locations = [0, 0.5, 1]
    gradient.startPoint = CGPoint(x: 0.5, y: 0)
    gradient.endPoint = CGPoint(x: 0.5, y: 1)
    gradient.actions = ["bounds": NSNull(), "position": NSNull()]
    layer?.addSublayer(gradient)

    for label in [elapsedLabel, remainingLabel, titleLabel] {
      label.textColor = .white
      label.lineBreakMode = .byTruncatingMiddle
      addSubview(label)
    }
    elapsedLabel.alignment = .left
    remainingLabel.alignment = .right
    titleLabel.alignment = .center
    titleLabel.textColor = NSColor(white: 1, alpha: 0.92)
    remainingLabel.addGestureRecognizer(NSClickGestureRecognizer(target: self, action: #selector(toggleRemaining)))
    remainingLabel.toolTip = "Click to switch between time left and total length"

    addSubview(seekBar)
    seekBar.onHover = { [unowned self] f in hoverFraction = f; updatePreview() }
    seekBar.onDrag = { [unowned self] f in hoverFraction = f; updatePreview(); updateTimes() }
    seekBar.onCommit = { [unowned self] f in
      guard player.info.state.active, let duration = player.info.videoDuration?.second, duration > 0 else { return }
      seekBar.value = f
      // Key frame seek: instant, also on a network drive. (Arrow keys still step exactly.)
      player.mpv.command(.seek, args: [String(format: "%.3f", duration * f), "absolute"], checkError: false)
      updatePreview()
    }

    volumeSlider.growsOnHover = false
    volumeSlider.onDrag = { [unowned self] f in player.setVolume(f * maxVolume) }
    volumeSlider.onCommit = { [unowned self] f in player.setVolume(f * maxVolume) }
    addSubview(volumeSlider)

    for b in [playButton, backButton, forwardButton, muteButton, audioButton, subButton, barsButton,
              speedButton, playlistButton, settingsButton, fullScreenButton] {
      b.target = self
      addSubview(b)
    }
    playButton.action = #selector(playPause)
    backButton.action = #selector(back10)
    forwardButton.action = #selector(forward10)
    muteButton.action = #selector(mute)
    speedButton.action = #selector(showSpeedMenu)
    for b in [audioButton, subButton, barsButton, playlistButton, settingsButton, fullScreenButton] {
      b.action = #selector(toolbar(_:))
    }

    previewView.isHidden = true
    player.isaPreviews.onUpdate = { [weak self] in
      guard let self, self.hoverFraction != nil else { return }
      self.updatePreview()
    }
  }

  required init?(coder: NSCoder) { fatalError() }

  private var maxVolume: Double { max(100, Double(Preference.integer(for: .maxVolume))) }

  // The bar swallows clicks between its buttons, so they don't pause the film or drag the window.
  override func mouseDown(with event: NSEvent) {}
  override func mouseUp(with event: NSEvent) {}
  override func mouseDragged(with event: NSEvent) {}
  override func rightMouseDown(with event: NSEvent) {}
  override func rightMouseUp(with event: NSEvent) {}
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }

  // MARK: Actions

  @objc private func playPause() { player.info.state == .paused ? player.resume() : player.pause() }
  @objc private func back10() { player.seek(relativeSecond: -10, option: .relative) }
  @objc private func forward10() { player.seek(relativeSecond: 10, option: .relative) }
  @objc private func mute() { player.toggleMute() }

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
    showRemaining.toggle()
    UserDefaults.standard.set(showRemaining, forKey: "isaShowRemainingTime")
    updateTimes()
  }

  @objc private func showSpeedMenu() {
    let menu = NSMenu()
    let current = player.mpv.getDouble(MPVOption.PlaybackControl.speed)
    for speed in [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0] {
      let item = NSMenuItem(title: speed == 1 ? "Normal" : "\(speed)×".replacingOccurrences(of: ".0×", with: "×"),
                            action: #selector(setSpeed(_:)), keyEquivalent: "")
      item.target = self
      item.representedObject = speed
      item.state = abs(current - speed) < 0.01 ? .on : .off
      menu.addItem(item)
    }
    menu.popUp(positioning: nil, at: NSPoint(x: 0, y: speedButton.bounds.height + 6), in: speedButton)
  }

  @objc private func setSpeed(_ sender: NSMenuItem) {
    if let speed = sender.representedObject as? Double { player.setSpeed(speed) }
  }

  // MARK: State

  /// Bring every control up to date with the player. Cheap; called from the UI sync timer.
  func refresh() {
    let info = player.info
    let duration = info.videoDuration?.second ?? 0
    let position = info.videoPosition?.second ?? 0
    if !seekBar.isDragging {
      seekBar.value = duration > 0 ? min(1, max(0, position / duration)) : 0
    }
    seekBar.secondary = duration > 0 && info.cacheTime > 0 ? min(1, Double(info.cacheTime) / duration) : 0
    updateTimes()

    let paused = info.state == .paused || !info.state.active
    playButton.symbols = [paused ? "play.fill" : "pause.fill"]
    let muted = info.isMuted || info.volume == 0
    muteButton.symbols = muted ? ["speaker.slash.fill"] : (info.volume < 34 ? ["speaker.wave.1.fill"] : ["speaker.wave.2.fill"])
    if !volumeSlider.isDragging { volumeSlider.value = min(1, info.volume / maxVolume) }
    let hasAudio = info.aid != 0
    muteButton.isEnabled = hasAudio
    barsButton.isOn = info.isaBlackBars.enabled
    barsButton.symbols = info.isaBlackBars.enabled ? ["rectangle.inset.filled", "arrow.up.and.down.square.fill"]
                                                   : ["rectangle.expand.vertical", "arrow.up.and.down.square"]
    subButton.symbols = [info.sid != 0 ? "captions.bubble.fill" : "captions.bubble"]
    fullScreenButton.symbols = mainWindow.fsState.isFullscreen ? ["arrow.down.right.and.arrow.up.left"]
                                                               : ["arrow.up.left.and.arrow.down.right"]
    if seekBar.marks.count != info.chapters.count { chaptersChanged() }
    let shown: String
    if !info.isNetworkResource, let url = info.currentURL {
      shown = url.deletingPathExtension().lastPathComponent
    } else {
      shown = player.getMediaTitle()
    }
    if titleLabel.stringValue != shown { titleLabel.stringValue = shown }
  }

  func chaptersChanged() {
    guard let duration = player.info.videoDuration?.second, duration > 0 else { seekBar.marks = []; return }
    seekBar.marks = player.info.chapters.map { $0.time.second / duration }
  }

  private func updateTimes() {
    let info = player.info
    guard let duration = info.videoDuration else { return }
    var position = info.videoPosition ?? .zero
    if seekBar.isDragging, let f = hoverFraction { position = VideoTime(duration.second * f) }
    elapsedLabel.stringValue = position.stringRepresentation
    let left = VideoTime(max(0, duration.second - position.second))
    remainingLabel.stringValue = showRemaining ? "-" + left.stringRepresentation : duration.stringRepresentation
  }

  // MARK: Layout

  override func layout() {
    super.layout()
    let s = ISAControlBar.scale(forWidth: bounds.width)
    scale = s
    gradient.frame = NSRect(x: 0, y: 0, width: bounds.width, height: bounds.height * 1.9)

    let margin = round(22 * s)
    let bottomPad = round(10 * s)
    let box = round(42 * s)            // button hit box
    let gap = round(4 * s)
    let seekRow = round(24 * s)
    let seekY = bottomPad + box + round(2 * s)

    // Seek row.
    let timeFont = NSFont.monospacedDigitSystemFont(ofSize: round(13 * s), weight: .medium)
    elapsedLabel.font = timeFont
    remainingLabel.font = timeFont
    let hours = (player.info.videoDuration?.second ?? 0) >= 3600
    let timeWidth = ceil((("-" + (hours ? "0:00:00" : "00:00")) as NSString).size(withAttributes: [.font: timeFont]).width) + 4
    let labelHeight = ceil(timeFont.ascender - timeFont.descender) + 2
    let labelY = seekY + (seekRow - labelHeight) / 2
    elapsedLabel.frame = NSRect(x: margin, y: labelY, width: timeWidth, height: labelHeight)
    remainingLabel.frame = NSRect(x: bounds.width - margin - timeWidth, y: labelY, width: timeWidth, height: labelHeight)
    let barX = margin + timeWidth + round(10 * s)
    seekBar.frame = NSRect(x: barX, y: seekY, width: max(40, bounds.width - 2 * barX), height: seekRow)
    seekBar.trackHeight = max(3, round(4 * s))

    // Buttons. Fewer of them when the window is narrow.
    let narrow = bounds.width < 620, tiny = bounds.width < 470
    speedButton.isHidden = narrow
    settingsButton.isHidden = narrow
    playlistButton.isHidden = tiny
    backButton.isHidden = tiny
    volumeSlider.isHidden = narrow

    var x = margin - round(8 * s)
    func placeLeft(_ view: NSView, width: CGFloat) {
      guard !view.isHidden else { return }
      view.frame = NSRect(x: x, y: bottomPad, width: width, height: box)
      x += width + gap
    }
    playButton.iconSize = 25 * s
    for b in [backButton, forwardButton, muteButton] { b.iconSize = 20 * s }
    placeLeft(playButton, width: box)
    placeLeft(backButton, width: box)
    placeLeft(forwardButton, width: box)
    placeLeft(muteButton, width: box)
    volumeSlider.trackHeight = max(3, round(3.5 * s))
    placeLeft(volumeSlider, width: round(76 * s))
    let leftEnd = x

    var rx = bounds.width - margin + round(8 * s)
    for b in [fullScreenButton, settingsButton, playlistButton, speedButton, barsButton, subButton, audioButton] where !b.isHidden {
      b.iconSize = 20 * s
      rx -= box
      b.frame = NSRect(x: rx, y: bottomPad, width: box, height: box)
      rx -= gap
    }
    let rightStart = rx

    // Title, centred in the window when it fits between the two groups.
    let titleFont = NSFont.systemFont(ofSize: round(14.5 * s), weight: .medium)
    titleLabel.font = titleFont
    let titleHeight = ceil(titleFont.ascender - titleFont.descender) + 2
    let free = rightStart - leftEnd - round(24 * s)
    titleLabel.isHidden = free < 90
    let half = min(bounds.width / 2 - leftEnd, rightStart - bounds.width / 2) - round(12 * s)
    let titleWidth = max(0, half * 2)
    titleLabel.frame = NSRect(x: bounds.width / 2 - titleWidth / 2, y: bottomPad + (box - titleHeight) / 2,
                              width: titleWidth, height: titleHeight)
    if hoverFraction != nil { updatePreview() }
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
    if args.first == "bars" { player.toggleBlackBars(); return }
    mainWindow.showUI()
    if args.first == "hover", args.count > 1, let f = Double(args[1]) {
      hoverFraction = f
      updatePreview()
    } else if args.first == "hide" {
      mainWindow.hideUI(force: true)
    }
  }

  func hidePreview() {
    hoverFraction = nil
    previewView.isHidden = true
  }

  private func updatePreview() {
    guard let f = hoverFraction, let duration = player.info.videoDuration?.second, duration > 0,
          !isHiddenOrHasHiddenAncestor, let host = superview else {
      previewView.isHidden = true
      return
    }
    let time = duration * f
    var text = VideoTime(time).stringRepresentation
    if let chapter = player.info.getChapter(forVideoTime: VideoTime(time)), !chapter.title.isEmpty,
       player.info.chapters.count > 1 {
      text = chapter.title + "\n" + text
    }
    let preview = player.isaPreviews.preview(at: time)
    let image = preview.flatMap { crop($0.image) }

    // About a quarter of the window, so it is easy to read on a big screen.
    let s = scale
    let width = round(min(760, max(230, host.bounds.width * 0.25)))
    var aspect = 16.0 / 9.0
    if let image { aspect = Double(image.width) / Double(max(1, image.height)) }
    else {
      let (w, h) = player.videoSizeForDisplay
      if w > 0, h > 0 { aspect = Double(w) / Double(h) }
    }
    aspect = min(3.2, max(0.5, aspect))
    var size = NSSize(width: width, height: round(width / aspect))
    let maxHeight = max(80, host.bounds.height - frame.maxY - 40 * s)
    if size.height > maxHeight { size = NSSize(width: round(maxHeight * aspect), height: maxHeight) }

    let hasPicture = player.isaPreviews.isActive
    previewView.show(image: image, pending: !(preview?.exact ?? false), text: text, pictureSize: size, scale: s,
                     hasPicture: hasPicture)
    let centre = host.convert(NSPoint(x: seekBar.xInWindow(for: f), y: 0), from: nil).x
    let x = min(max(centre - previewView.frame.width / 2, 12 * s), host.bounds.width - previewView.frame.width - 12 * s)
    let seekTop = convert(seekBar.frame, to: host).maxY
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

  /// The window was resized, went full screen or moved to another screen.
  func isaControlBarWindowChanged() {
    guard let bar = isaControlBar else { return }
    let h = isaControlBarHeight
    if isaControlBarHeightConstraint?.constant != h { isaControlBarHeightConstraint?.constant = h }
    bar.needsLayout = true
  }
}
