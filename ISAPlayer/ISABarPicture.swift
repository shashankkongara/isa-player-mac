//
//  ISABarPicture.swift
//  ISA Player
//
//  The real playback bar with sample values over a drawn film scene, for the Settings pages.
//

import Cocoa

// MARK: - A picture of the bar over a drawn film scene

/// The real bar view with sample values, over a simple evening landscape.
final class ISABarPicture: NSView {
  private let sky = CAGradientLayer()
  private let hills = CAShapeLayer()
  private let front = CAShapeLayer()
  let face: ISABarFace
  /// Width of the window the picture stands for.
  var windowWidth: CGFloat = 1440 { didSet { needsLayout = true } }
  /// A click on a control of the picture tells which it is (the character studio); nil: the picture ignores the mouse.
  var onControl: ((ISAThemeKey) -> Void)?

  static func sample(_ layout: ISABarLayout) -> ISABarFace.State {
    var s = ISABarFace.State()
    s.paused = false
    s.position = 0.38
    s.buffered = 0.5
    s.chapters = [0, 0.16, 0.33, 0.56, 0.78]
    s.elapsed = "42:10"
    s.remaining = "-1:08:35"
    s.audioName = "English"
    s.subtitlesOn = false
    s.title = "The Long Way Home"
    s.subtitle = "Harbour Lights · Season 1 · Episode 8"
    s.badges = ["4K", "DOLBY VISION", "5.1"]
    s.endsAt = "Ends at 9:42 PM"
    return s
  }

  init(layout: ISABarLayout, moving: Bool) {
    face = ISABarFace(design: layout, style: ISABarDesign.style(layout))
    face.allowsMotion = moving
    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = true
    layer?.cornerRadius = 8
    sky.colors = [0x1C2B4A, 0x50567E, 0xC98A6B].map { ISABarPalette.hex($0).cgColor }
    sky.locations = [0, 0.5, 1]
    sky.startPoint = CGPoint(x: 0.5, y: 1)
    sky.endPoint = CGPoint(x: 0.5, y: 0)
    hills.fillColor = ISABarPalette.hex(0x34405C).cgColor
    front.fillColor = ISABarPalette.hex(0x1A2233).cgColor
    for l in [sky, hills, front] { layer?.addSublayer(l) }
    addSubview(face)
    face.show(Self.sample(layout))
  }

  required init?(coder: NSCoder) { fatalError() }

  func refresh() {
    face.set(design: face.design, style: ISABarDesign.style(face.design))
    needsLayout = true
  }

  func set(_ layout: ISABarLayout) {
    face.set(design: layout, style: ISABarDesign.style(layout))
    face.show(Self.sample(layout))
    needsLayout = true
  }

  override func layout() {
    super.layout()
    let k = bounds.width / windowWidth
    guard k > 0 else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    sky.frame = bounds
    let w = bounds.width, h = bounds.height
    func land(_ base: CGFloat, _ height: CGFloat, _ peaks: [(CGFloat, CGFloat)]) -> CGPath {
      let p = CGMutablePath()
      p.move(to: CGPoint(x: 0, y: 0))
      p.addLine(to: CGPoint(x: 0, y: h * base))
      var last: CGFloat = 0
      for (x, y) in peaks {
        let mid = (last + x) / 2 * w
        p.addCurve(to: CGPoint(x: x * w, y: h * (base + height * y)), control1: CGPoint(x: mid, y: p.currentPoint.y), control2: CGPoint(x: mid, y: h * (base + height * y)))
        last = x
      }
      p.addLine(to: CGPoint(x: w, y: 0))
      p.closeSubpath()
      return p
    }
    hills.path = land(0.48, 0.25, [(0.22, 0.9), (0.42, 0.2), (0.68, 1), (0.86, 0.35), (1, 0.6)])
    front.path = land(0.34, 0.2, [(0.15, 0.1), (0.38, 0.8), (0.62, 0.15), (0.85, 0.7), (1, 0.4)])
    CATransaction.commit()
    // Like a window `windowWidth` points wide, made smaller as a whole.
    let scale = k * min(2.2, max(0.62, windowWidth / 1440))
    face.fixedScale = scale
    face.frame = NSRect(x: 0, y: 0, width: bounds.width, height: ISABarFace.height(scale: scale, design: face.design, style: face.style))
    face.needsLayout = true
  }

  override func hitTest(_ point: NSPoint) -> NSView? { onControl != nil && frame.contains(point) ? self : nil }

  private var dragged: ISABarSlider?
  override func mouseDown(with event: NSEvent) {
    let p = face.convert(event.locationInWindow, from: nil)
    if let b = face.allButtons.first(where: { !$0.isHidden && $0.frame.contains(p) }), let k = ISAThemeKey.allCases.first(where: { face.button($0) === b }) {
      // Iron Man's reactor powers down and up: its button turns between play and pause, which starts the effect.
      if k == .play, ISATheme.character == .im { var s = face.state; s.paused.toggle(); face.show(s) } else { face.previewTheme(k) }
      onControl?(k)
      return
    }
    for (s, k) in [(face.seekBar, ISAThemeKey.seek), (face.volumeSlider, .volS)] where !s.isHidden && s.frame.insetBy(dx: 0, dy: -6).contains(p) {
      dragged = s
      slide(to: p)
      onControl?(k)
      return
    }
  }
  override func mouseDragged(with event: NSEvent) { slide(to: face.convert(event.locationInWindow, from: nil)) }
  override func mouseUp(with event: NSEvent) { dragged = nil }
  private func slide(to p: NSPoint) {
    guard let s = dragged else { return }
    let r = s.bandFrame
    s.value = Double(min(1, max(0, (p.x - r.minX) / max(1, r.width))))
  }
}

