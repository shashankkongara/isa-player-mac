//
//  ISAAssistantOrb.swift
//  ISA Player
//
//  Isa's orb (Beta): a small glowing sphere of slowly turning colour, drawn with Core Animation only
//  (gradient layers, one blur, a glass highlight and a glow) – no images, no per-frame drawing on
//  the CPU. Its state shows what the assistant is doing:
//    idle       slow breathing
//    listening  swells with the microphone level
//    thinking   faster swirl and a quick pulse, cooler colours
//    answering  gentle flow while the answer arrives or is spoken
//    error      a short dim, then idle again
//  Animations are removed when the orb leaves the window.
//

import Cocoa
import QuartzCore

final class ISAAssistantOrb: NSView {
  enum State: Equatable { case idle, listening, thinking, answering, error }

  var state: State = .idle { didSet { if state != oldValue { applyState() } } }
  var onClick: (() -> Void)?

  private let glow = CALayer()
  private let body = CALayer()
  private let swirl = CALayer()
  private let blobs: [CAGradientLayer] = (0..<4).map { _ in CAGradientLayer() }
  private let shine = CAGradientLayer()
  private let rim = CALayer()
  private var level: CGFloat = 0
  private var errorReset: DispatchWorkItem?

  /// Warm (coral / magenta / amber) for most states, cool (violet / cyan / blue) while thinking.
  private static let warm: [NSColor] = [
    NSColor(srgbRed: 1.00, green: 0.36, blue: 0.40, alpha: 1), NSColor(srgbRed: 0.93, green: 0.30, blue: 0.86, alpha: 1),
    NSColor(srgbRed: 1.00, green: 0.66, blue: 0.30, alpha: 1), NSColor(srgbRed: 0.42, green: 0.52, blue: 1.00, alpha: 1),
  ]
  private static let cool: [NSColor] = [
    NSColor(srgbRed: 0.45, green: 0.40, blue: 1.00, alpha: 1), NSColor(srgbRed: 0.20, green: 0.78, blue: 1.00, alpha: 1),
    NSColor(srgbRed: 0.85, green: 0.35, blue: 1.00, alpha: 1), NSColor(srgbRed: 1.00, green: 0.42, blue: 0.55, alpha: 1),
  ]

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layerUsesCoreImageFilters = true
    layer?.masksToBounds = false

    glow.backgroundColor = NSColor.clear.cgColor
    glow.shadowColor = ISAAssistantOrb.warm[0].cgColor
    glow.shadowOpacity = 0.5
    glow.shadowOffset = .zero
    layer?.addSublayer(glow)

    body.masksToBounds = true
    body.backgroundColor = NSColor(srgbRed: 0.16, green: 0.05, blue: 0.22, alpha: 1).cgColor
    layer?.addSublayer(body)

    body.addSublayer(swirl)
    for (i, blob) in blobs.enumerated() {
      blob.type = .radial
      blob.startPoint = CGPoint(x: 0.5, y: 0.5)
      blob.endPoint = CGPoint(x: 1, y: 1)
      setColor(blob, ISAAssistantOrb.warm[i])
      swirl.addSublayer(blob)
    }
    if let blur = CIFilter(name: "CIGaussianBlur") {
      blur.setDefaults()
      blur.setValue(6, forKey: kCIInputRadiusKey)
      swirl.filters = [blur]
    }

    shine.type = .radial
    shine.colors = [NSColor(white: 1, alpha: 0.32).cgColor, NSColor(white: 1, alpha: 0).cgColor]
    shine.startPoint = CGPoint(x: 0.5, y: 0.5)
    shine.endPoint = CGPoint(x: 1, y: 1)
    body.addSublayer(shine)

    rim.borderColor = NSColor(white: 1, alpha: 0.22).cgColor
    rim.borderWidth = 1
    body.addSublayer(rim)
    setAccessibilityRole(.button)
    setAccessibilityLabel(ISAAssistant.displayName)
  }

  required init?(coder: NSCoder) { fatalError() }

  private func setColor(_ blob: CAGradientLayer, _ color: NSColor) {
    blob.colors = [color.cgColor, color.withAlphaComponent(0.75).cgColor, color.withAlphaComponent(0).cgColor]
    blob.locations = [0, 0.5, 1]
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    let d = min(bounds.width, bounds.height)
    let rect = CGRect(x: (bounds.width - d) / 2, y: (bounds.height - d) / 2, width: d, height: d)
    for l in [glow, body] {
      l.bounds = CGRect(origin: .zero, size: rect.size)
      l.position = CGPoint(x: rect.midX, y: rect.midY)
      l.cornerRadius = d / 2
    }
    glow.shadowPath = CGPath(ellipseIn: glow.bounds.insetBy(dx: d * 0.08, dy: d * 0.08), transform: nil)
    glow.shadowRadius = max(4, d * 0.32)
    swirl.bounds = CGRect(x: 0, y: 0, width: d * 1.4, height: d * 1.4)
    swirl.position = CGPoint(x: d / 2, y: d / 2)
    let offsets: [CGPoint] = [CGPoint(x: -0.22, y: 0.18), CGPoint(x: 0.24, y: 0.14), CGPoint(x: 0.05, y: -0.26), CGPoint(x: -0.12, y: -0.08)]
    for (i, blob) in blobs.enumerated() {
      let size = d * (i == 3 ? 0.75 : 0.95)
      blob.bounds = CGRect(x: 0, y: 0, width: size, height: size)
      blob.position = CGPoint(x: d * 0.7 + offsets[i].x * d, y: d * 0.7 + offsets[i].y * d)
    }
    if let blur = swirl.filters?.first as? CIFilter { blur.setValue(max(2, d * 0.09), forKey: kCIInputRadiusKey) }
    shine.bounds = CGRect(x: 0, y: 0, width: d * 0.7, height: d * 0.7)
    shine.position = CGPoint(x: d * 0.36, y: d * 0.7)
    rim.frame = CGRect(x: 0, y: 0, width: d, height: d)
    rim.cornerRadius = d / 2
    CATransaction.commit()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window == nil { stopAnimations() } else { applyState() }
  }

  private func stopAnimations() {
    [glow, body, swirl].forEach { $0.removeAllAnimations() }
    blobs.forEach { $0.removeAllAnimations() }
  }

  // MARK: States

  private func spin(_ duration: CFTimeInterval) {
    // Keep the current angle so a speed change doesn't jump.
    let current = (swirl.presentation()?.value(forKeyPath: "transform.rotation.z") as? CGFloat) ?? 0
    let a = CABasicAnimation(keyPath: "transform.rotation.z")
    a.fromValue = current
    a.toValue = current - 2 * .pi
    a.duration = duration
    a.repeatCount = .infinity
    swirl.add(a, forKey: "spin")
    // Each blob also drifts around its own place, so the colours mix rather than just turn.
    for (i, blob) in blobs.enumerated() {
      let drift = CAKeyframeAnimation(keyPath: "transform.translation")
      let r = bounds.width * 0.08
      drift.values = (0...4).map { k -> NSValue in
        let t = Double(k) / 4 * 2 * .pi + Double(i)
        return NSValue(size: NSSize(width: cos(t) * r, height: sin(t * 1.3) * r))
      }
      drift.duration = duration * (0.6 + 0.15 * Double(i))
      drift.repeatCount = .infinity
      drift.calculationMode = .cubic
      blob.add(drift, forKey: "drift")
    }
  }

  private func pulse(from: CGFloat, to: CGFloat, duration: CFTimeInterval) {
    let a = CABasicAnimation(keyPath: "transform.scale")
    a.fromValue = from
    a.toValue = to
    a.duration = duration
    a.autoreverses = true
    a.repeatCount = .infinity
    a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
    body.add(a, forKey: "pulse")
    glow.add(a, forKey: "pulse")
  }

  private func palette(_ colors: [NSColor], glowColor: NSColor) {
    CATransaction.begin()
    CATransaction.setAnimationDuration(0.6)
    for (i, blob) in blobs.enumerated() { setColor(blob, colors[i]) }
    glow.shadowColor = glowColor.cgColor
    CATransaction.commit()
  }

  private func applyState() {
    guard window != nil else { return }
    errorReset?.cancel()
    CATransaction.begin()
    CATransaction.setAnimationDuration(0.35)
    body.opacity = 1
    glow.opacity = 1
    CATransaction.commit()
    body.removeAnimation(forKey: "pulse")
    glow.removeAnimation(forKey: "pulse")
    if state != .listening {
      CATransaction.begin()
      CATransaction.setAnimationDuration(0.3)
      body.transform = CATransform3DIdentity
      glow.transform = CATransform3DIdentity
      CATransaction.commit()
    }
    switch state {
    case .idle:
      palette(ISAAssistantOrb.warm, glowColor: ISAAssistantOrb.warm[0])
      spin(14)
      pulse(from: 0.965, to: 1.0, duration: 2.6)
      glow.shadowOpacity = 0.75
    case .listening:
      palette(ISAAssistantOrb.warm, glowColor: ISAAssistantOrb.warm[1])
      spin(5)
      glow.shadowOpacity = 0.8
      setLevel(level)
    case .thinking:
      palette(ISAAssistantOrb.cool, glowColor: ISAAssistantOrb.cool[0])
      spin(2.4)
      pulse(from: 0.93, to: 1.02, duration: 0.55)
      glow.shadowOpacity = 0.9
    case .answering:
      palette(ISAAssistantOrb.warm, glowColor: ISAAssistantOrb.warm[0])
      spin(4.5)
      pulse(from: 0.98, to: 1.05, duration: 1.1)
      glow.shadowOpacity = 0.85
    case .error:
      spin(14)
      CATransaction.begin()
      CATransaction.setAnimationDuration(0.25)
      body.opacity = 0.45
      glow.opacity = 0.2
      CATransaction.commit()
      let item = DispatchWorkItem { [weak self] in self?.state = .idle }
      errorReset = item
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.4, execute: item)
    }
  }

  /// Microphone level 0…1 (listening only).
  func setLevel(_ value: Float) { setLevel(CGFloat(value)) }

  private func setLevel(_ value: CGFloat) {
    level = value
    guard state == .listening else { return }
    CATransaction.begin()
    CATransaction.setAnimationDuration(0.09)
    let s = 1 + 0.2 * value
    body.transform = CATransform3DMakeScale(s, s, 1)
    glow.transform = body.transform
    glow.shadowOpacity = Float(0.7 + 0.3 * value)
    CATransaction.commit()
  }

  override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric) }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) {}
  override func mouseUp(with event: NSEvent) {
    if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?() }
  }
}
