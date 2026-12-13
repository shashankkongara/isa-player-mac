//
//  ISAControlBar.swift
//  ISA Player
//
//  The on-screen playback controls: one bar over the bottom of the picture.
//
//      0:42:10  ━━━━━━━━━━━●────────────────────────────────  -1:31:05
//      ▶  ↺10  ↻10  🔊━━          Film title            ♪  CC  ▭  ⏲  ⚙  ⛶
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
  var symbols: [String] = [] {
    didSet { if symbols != oldValue { crossFade(); needsDisplay = true } }
  }
  /// Shown instead of the icon when set (e.g. "1.5×" on the speed button).
  var text: String? { didSet { if text != oldValue { crossFade(); needsDisplay = true } } }
  /// Icon height in points (set by the bar for the current scale).
  var iconSize: CGFloat = 20 { didSet { needsDisplay = true } }
  /// Highlighted (feature on, or its panel open).
  var isOn = false { didSet { if isOn != oldValue { animate() } } }
  private var hovering = false { didSet { animate() } }
  private var pressed = false { didSet { animate() } }

  // Eased 0...1 values, so hover, press and "on" fade instead of snapping.
  private var hoverAmount: CGFloat = 0
  private var pressAmount: CGFloat = 0
  private var onAmount: CGFloat = 0
  private var timer: Timer?
  private var lastTick: CFTimeInterval = 0

  init(symbols: [String], tag: Int = 0, toolTip: String) {
    super.init(frame: .zero)
    wantsLayer = true
    self.symbols = symbols
    self.tag = tag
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

  /// One animation step; false when everything has arrived.
  private func step() -> Bool {
    let now = CACurrentMediaTime()
    let dt = CGFloat(min(0.05, now - lastTick))
    lastTick = now
    var moving = false
    func ease(_ v: inout CGFloat, _ target: CGFloat, _ time: CGFloat) {
      v += (target - v) * (1 - exp(-dt / time))
      if abs(target - v) < 0.005 { v = target } else { moving = true }
    }
    ease(&hoverAmount, hovering ? 1 : 0, hovering ? 0.05 : 0.12)
    ease(&pressAmount, pressed ? 1 : 0, pressed ? 0.03 : 0.09)
    ease(&onAmount, isOn ? 1 : 0, 0.08)
    return moving
  }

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
    // Soft round backdrop on hover / when on.
    let backdrop = max(hoverAmount * 0.14, onAmount * 0.2)
    if backdrop > 0.005 {
      let d = min(bounds.width, bounds.height) * (0.86 + 0.06 * hoverAmount - 0.06 * pressAmount)
      NSColor(white: 1, alpha: backdrop).setFill()
      NSBezierPath(ovalIn: NSRect(x: (bounds.width - d) / 2, y: (bounds.height - d) / 2, width: d, height: d)).fill()
    }
    let grow = 1 + 0.1 * hoverAmount - 0.14 * pressAmount
    let alpha = 0.86 + 0.14 * max(hoverAmount, onAmount) - 0.3 * pressAmount

    if let text {
      let font = NSFont.monospacedDigitSystemFont(ofSize: round(iconSize * 0.72 * grow), weight: .bold)
      let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor(white: 1, alpha: alpha)]
      let size = (text as NSString).size(withAttributes: attributes)
      (text as NSString).draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2),
                              withAttributes: attributes)
      return
    }
    let config = NSImage.SymbolConfiguration(pointSize: iconSize * grow, weight: .semibold)
    guard let image = NSImage.sf(symbols, withConfiguration: config) else { return }
    let s = image.size
    let rect = NSRect(x: (bounds.width - s.width) / 2, y: (bounds.height - s.height) / 2, width: s.width, height: s.height)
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
  private(set) var isDragging = false { didSet { needsDisplay = true } }

  /// Mouse over the bar (fraction) or gone (nil).
  var onHover: ((Double?) -> Void)?
  /// While dragging.
  var onDrag: ((Double) -> Void)?
  /// Click, or the end of a drag.
  var onCommit: ((Double) -> Void)?

  /// Room around the bar, inside this view, for the knob's glow and ring to draw into. The mouse
  /// only counts inside `band`.
  var bleed: CGFloat = 0 { didSet { if bleed != oldValue { needsDisplay = true; updateTrackingAreas() } } }
  private var inset: CGFloat { 1 + bleed }
  var band: NSRect { bounds.insetBy(dx: bleed, dy: bleed) }
  /// `band` in the superview's coordinates.
  var bandFrame: NSRect { frame.insetBy(dx: bleed, dy: bleed) }

  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let hit = super.hitTest(point) else { return nil }
    return hit === self && !band.contains(convert(point, from: superview)) ? nil : hit
  }

  // Animation. Everything the bar draws eases toward its target instead of jumping: the track
  // thickening and the knob appearing (`grow`), the knob swelling with a glow while held
  // (`press`), the filled part gliding to a new position (`shown`), and a ring that spreads from
  // the knob when a new position is chosen (`ripple`). A timer runs only while something moves.
  private var grow: CGFloat = 0
  private var press: CGFloat = 0
  private var shown: Double = 0
  private var ripple: CGFloat?
  private var animator: Timer?
  private var lastTick: CFTimeInterval = 0
  static var animationsOn: Bool { UserDefaults.standard.object(forKey: "isaBarAnimations") as? Bool ?? true }

  private var growTarget: CGFloat { growsOnHover && (hoverFraction != nil || isDragging) ? 1 : 0 }
  /// Pointer held down and actually moved: the knob follows it directly. A plain click instead
  /// glides the knob from where it was to the clicked spot.
  private var dragMoved = false
  private var dragStartX: CGFloat = 0
  private var shownTarget: Double { isDragging && dragMoved ? (hoverFraction ?? value) : value }
  private var glide: (from: Double, to: Double, start: CFTimeInterval, duration: CFTimeInterval)?

  /// For tests without a mouse (`isa-ui hover` / `press` / `release`).
  func simulate(hover: Double?, pressed: Bool) {
    let wasPressed = isDragging
    hoverFraction = hover
    isDragging = pressed && hover != nil
    if wasPressed, !isDragging, let hover { pulse(); onCommit?(hover) }
    dragMoved = false
  }

  /// Start the ring that spreads from the knob (a new position was chosen).
  func pulse() {
    guard ISABarSlider.animationsOn else { return }
    ripple = 0
    needsDisplay = true
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window == nil { animator?.invalidate(); animator = nil }
  }

  /// Move every animated value one step toward its target; true while anything is still moving.
  private func step(_ dt: CGFloat) -> Bool {
    guard ISABarSlider.animationsOn, window != nil else {
      grow = growTarget; press = isDragging ? 1 : 0; shown = shownTarget; ripple = nil
      return false
    }
    var moving = false
    func ease(_ v: inout CGFloat, to target: CGFloat, time: CGFloat) {
      guard v != target else { return }
      v += (target - v) * (1 - exp(-dt / time))
      if abs(target - v) < 0.004 { v = target } else { moving = true }
    }
    ease(&grow, to: growTarget, time: growTarget > grow ? 0.045 : 0.09)
    ease(&press, to: isDragging ? 1 : 0, time: 0.06)
    let target = shownTarget
    let now = CACurrentMediaTime()
    if isDragging && dragMoved {
      // Under the pointer: no lag.
      shown = target
      glide = nil
    } else if abs(target - (glide?.to ?? shown)) > 0.002 {
      // A jump (click, arrow keys, chapter): glide there. Longer jumps take a little longer.
      let distance = abs(target - shown) * Double(max(1, bounds.width - 2 * inset))
      glide = (shown, target, now, min(0.55, 0.28 + distance / 4000))
    } else if glide == nil {
      // Normal playback: tiny steps, follow directly.
      shown = target
    }
    if let g = glide {
      let t = min(1, (now - g.start) / g.duration)
      // Ease out with a soft start: quick off the mark, settling gently on the spot.
      let e = t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
      shown = g.from + (g.to - g.from) * e
      if t >= 1 { shown = g.to; glide = nil } else { moving = true }
    }
    if let r = ripple {
      let next = r + dt / 0.55
      ripple = next >= 1 ? nil : next
      moving = moving || next < 1
    }
    return moving
  }

  private func animate() {
    let now = CACurrentMediaTime()
    let dt = animator == nil ? 1.0 / 60 : min(0.05, now - lastTick)
    lastTick = now
    let moving = step(CGFloat(dt))
    if moving, animator == nil {
      let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
        guard let self else { return }
        self.needsDisplay = true
      }
      animator = timer
      RunLoop.main.add(timer, forMode: .common)
    } else if !moving {
      animator?.invalidate()
      animator = nil
    }
  }

  func fraction(atWindowPoint p: NSPoint) -> Double {
    let x = convert(p, from: nil).x
    return Double(min(1, max(0, (x - inset) / max(1, bounds.width - 2 * inset))))
  }

  func xInWindow(for fraction: Double) -> CGFloat {
    convert(NSPoint(x: inset + CGFloat(fraction) * (bounds.width - 2 * inset), y: 0), to: nil).x
  }

  override func updateTrackingAreas() {
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: band, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways],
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
    dragMoved = false
    dragStartX = event.locationInWindow.x
    var f = fraction(atWindowPoint: event.locationInWindow)
    hoverFraction = f
    onDrag?(f)
    // `.periodic` events keep the animation moving while the mouse is held still.
    NSEvent.startPeriodicEvents(afterDelay: 0, withPeriod: 1.0 / 60)
    while let e = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged, .periodic]) {
      if e.type == .periodic {
        if animator != nil { needsDisplay = true; displayIfNeeded() }
        continue
      }
      f = fraction(atWindowPoint: e.locationInWindow)
      hoverFraction = f
      if e.type == .leftMouseUp { break }
      if abs(e.locationInWindow.x - dragStartX) > 4 { dragMoved = true }
      onDrag?(f)
    }
    NSEvent.stopPeriodicEvents()
    isDragging = false
    needsDisplay = true
    pulse()
    onCommit?(f)
    dragMoved = false
    // The mouse may have been released outside the bar.
    if let w = window, !band.contains(convert(w.mouseLocationOutsideOfEventStream, from: nil)) {
      hoverFraction = nil
      onHover?(nil)
    }
  }

  override func scrollWheel(with event: NSEvent) {
    // Left to the window (seek / volume by scrolling, as set in Settings).
    nextResponder?.scrollWheel(with: event)
  }

  override func draw(_ dirtyRect: NSRect) {
    animate()
    if growsOnHover, ViewLayer.isaProbePath != nil { ViewLayer.isaProbeNote(String(format: "S %.4f", shown)) }
    let h = trackHeight * (1 + 0.75 * grow)
    let track = NSRect(x: inset, y: (bounds.height - h) / 2, width: bounds.width - 2 * inset, height: h)
    let radius = h / 2
    func rect(_ fraction: Double) -> NSRect {
      var r = track
      r.size.width = max(h, track.width * CGFloat(min(1, fraction)))
      return r
    }
    func bar(_ fraction: Double, _ color: NSColor) {
      guard fraction > 0 else { return }
      color.setFill()
      NSBezierPath(roundedRect: rect(fraction), xRadius: radius, yRadius: radius).fill()
    }
    bar(1, NSColor(white: 1, alpha: 0.28))
    bar(secondary, NSColor(white: 1, alpha: 0.30))
    if growsOnHover, let hf = hoverFraction, !isDragging, hf > shown { bar(hf, NSColor(white: 1, alpha: 0.25 * grow)) }
    let position = min(1, max(0, shown))
    if position > 0 {
      // The played part warms up toward the knob.
      let path = NSBezierPath(roundedRect: rect(position), xRadius: radius, yRadius: radius)
      if growsOnHover, let gradient = NSGradient(starting: ISAControlBar.accent, ending: ISAControlBar.accentHot) {
        gradient.draw(in: path, angle: 0)
      } else {
        ISAControlBar.accent.setFill()
        path.fill()
      }
    }

    if !marks.isEmpty {
      NSColor(white: 0, alpha: 0.55).setFill()
      for m in marks where m > 0.002 && m < 0.998 {
        NSRect(x: track.minX + track.width * CGFloat(m) - 1, y: track.minY, width: 2, height: track.height).fill()
      }
    }

    let x = track.minX + track.width * CGFloat(position)
    let midY = bounds.midY
    func circle(_ diameter: CGFloat) -> NSBezierPath {
      NSBezierPath(ovalIn: NSRect(x: x - diameter / 2, y: midY - diameter / 2, width: diameter, height: diameter))
    }
    // Knob: always for the volume slider, growing in on hover for the seek bar.
    let base = growsOnHover ? trackHeight * 1.75 * 2.3 * grow : trackHeight * 3
    let d = base * (1 + 0.3 * press)
    // Ring spreading out after a new position is chosen.
    if let r = ripple, growsOnHover {
      let eased = 1 - pow(1 - r, 3)
      let ring = circle(max(d, trackHeight * 4) * (1 + 2.2 * eased))
      ring.lineWidth = max(1, trackHeight * 0.6 * (1 - eased))
      ISAControlBar.accentHot.withAlphaComponent(0.75 * (1 - r)).setStroke()
      ring.stroke()
    }
    guard d > 0.5 else { return }
    // Glow while the knob is held.
    if press > 0.01 {
      ISAControlBar.accentHot.withAlphaComponent(0.28 * press).setFill()
      circle(d * (1 + 0.9 * press)).fill()
    }
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(white: 0, alpha: 0.5)
    shadow.shadowBlurRadius = 3
    shadow.set()
    (growsOnHover ? ISAControlBar.accentHot : NSColor.white).setFill()
    circle(d).fill()
    NSGraphicsContext.restoreGraphicsState()
    if growsOnHover, press > 0.01 {
      // A bright centre while held.
      NSColor(white: 1, alpha: 0.9 * press).setFill()
      circle(d * 0.36).fill()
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
  /// The warmer end of the played part of the seek bar, and its knob.
  static let accentHot = NSColor(srgbRed: 1.0, green: 0.27, blue: 0.36, alpha: 1)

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
  private let settingsButton = ISABarButton(symbols: ["slider.horizontal.3"],
                                            tag: Preference.ToolBarButton.settings.rawValue, toolTip: "Video, audio and subtitle settings")
  private let fullScreenButton = ISABarButton(symbols: ["arrow.up.left.and.arrow.down.right"],
                                              tag: Preference.ToolBarButton.fullScreen.rawValue, toolTip: "Full screen (F)")

  private(set) var scale: CGFloat = 1
  private var hoverFraction: Double?
  private var pendingSeek: (fraction: Double, at: CFTimeInterval)?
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
      pendingSeek = (f, CACurrentMediaTime())
      // Key frame seek: instant, also on a network drive. (Arrow keys still step exactly.)
      player.mpv.command(.seek, args: [String(format: "%.3f", duration * f), "absolute"], checkError: false)
      updatePreview()
    }

    volumeSlider.growsOnHover = false
    volumeSlider.onDrag = { [unowned self] f in player.setVolume(f * maxVolume) }
    volumeSlider.onCommit = { [unowned self] f in player.setVolume(f * maxVolume) }
    addSubview(volumeSlider)

    for b in [playButton, backButton, forwardButton, muteButton, audioButton, subButton, barsButton,
              speedButton, settingsButton, fullScreenButton] {
      b.target = self
      addSubview(b)
    }
    playButton.action = #selector(playPause)
    backButton.action = #selector(back10)
    forwardButton.action = #selector(forward10)
    muteButton.action = #selector(mute)
    speedButton.action = #selector(showSpeedPanel)
    audioButton.action = #selector(showAudioPanel)
    subButton.action = #selector(showSubtitlePanel)
    for b in [barsButton, settingsButton, fullScreenButton] {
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

  // MARK: Panels (audio, subtitles, speed)

  private(set) var panel: ISAMenuPanel?
  var isPanelOpen: Bool { panel.map { !$0.isClosing } ?? false }

  func closePanel(animated: Bool = true) { panel?.close(animated: animated) }

  private func open(_ title: String, _ sections: [ISAMenuPanel.Section], from button: ISABarButton) {
    let wasSame = panel?.anchor === button && isPanelOpen
    closePanel(animated: !wasSame)
    guard !wasSame, let host = superview else { return }
    let p = ISAMenuPanel(title: title, sections: sections, scale: scale)
    p.onClose = { [weak self, weak p] in
      guard let self, self.panel === p else { return }
      self.panel = nil
      button.isOn = false
      self.refresh()
    }
    panel = p
    button.isOn = true
    hidePreview()
    p.show(in: host, above: button, floor: convert(bounds, to: host).minY + seekBar.frame.maxY - seekBar.bleed)
  }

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

  @objc private func showAudioPanel() {
    let tracks = player.info.audioTracks
    let items: [ISAMenuPanel.Item] = tracks.map { track in
      let (title, detail) = describe(track)
      return .init(title: title, detail: detail, checked: track.id == player.info.aid) { [weak self] in
        self?.player.setTrack(track.id, forType: .audio)
      }
    }
    let empty = [ISAMenuPanel.Item(title: "No audio tracks", action: {})]
    open("Audio", [.init(items: items.isEmpty ? empty : items)], from: audioButton)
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
         from: subButton)
  }

  @objc private func showSpeedPanel() {
    let current = player.mpv.getDouble(MPVOption.PlaybackControl.speed)
    let items: [ISAMenuPanel.Item] = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0].map { speed in
      .init(title: speed == 1 ? "Normal" : ISAControlBar.speedText(speed),
            checked: abs(current - speed) < 0.01) { [weak self] in self?.player.setSpeed(speed) }
    }
    open("Playback speed", [.init(items: items)], from: speedButton)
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
       abs(position / duration - pending.fraction) * duration < 8 || CACurrentMediaTime() - pending.at > 4 {
      pendingSeek = nil
    }
    if !seekBar.isDragging, pendingSeek == nil {
      // Until the player reaches a spot that was just clicked, the knob stays there instead of
      // jumping back to the old position for a moment.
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
    let speed = info.playSpeed
    speedButton.text = abs(speed - 1) < 0.001 ? nil : ISAControlBar.speedText(speed)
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
    seekBar.bleed = min(barX - 2, seekY - 1, round(14 * s))
    seekBar.frame = NSRect(x: barX, y: seekY, width: max(40, bounds.width - 2 * barX), height: seekRow)
      .insetBy(dx: -seekBar.bleed, dy: -seekBar.bleed)
    seekBar.trackHeight = max(3, round(4 * s))

    // Buttons. Fewer of them when the window is narrow.
    let narrow = bounds.width < 620, tiny = bounds.width < 470
    speedButton.isHidden = narrow
    settingsButton.isHidden = narrow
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
    for b in [fullScreenButton, settingsButton, speedButton, barsButton, subButton, audioButton] where !b.isHidden {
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
    if args.first == "probe", args.count > 1 {
      if args[1] == "off" { ViewLayer.isaProbeFlush(); ViewLayer.isaProbePath = nil } else { ViewLayer.isaProbePath = args[1] }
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
      default: closePanel()
      }
      return
    }
    if args.first == "fullscreen" { mainWindow.toggleWindowFullScreen(); return }
    mainWindow.showUI()
    if ["hover", "press", "release"].contains(args.first ?? ""), args.count > 1, let f = Double(args[1]) {
      hoverFraction = f
      seekBar.simulate(hover: f, pressed: args.first == "press")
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
    let seekTop = convert(seekBar.bandFrame, to: host).maxY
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
    bar.closePanel(animated: false)
  }
}
