//
//  ISAAppIcon.swift
//  ISA Player
//
//  The app icons the user can choose from (Settings > App Icon). The artwork is ISAPlayer/AppIcons/<id>.svg, a full square made by
//  isa-lab/app-icons/make.py; the shape, edge light and shadow of a Mac icon are added here.
//
//  The Gem is the icon the app is built with, so choosing it only takes the custom icon away. Any other choice is set on the
//  app itself, like pasting a picture in Finder's Get Info: it shows in the Dock (open or not), Finder and Spotlight. An update
//  replaces the app and with it the custom icon; `applySaved` puts it back at the next launch.
//

import Cocoa

extension Notification.Name {
  static let isaAppIconChanged = Notification.Name("isaAppIconChanged")
}

struct ISAAppIcon: Equatable {
  let id: String
  let name: String

  static let gems: [ISAAppIcon] = [
    .init(id: "gem", name: "Gem"), .init(id: "gem-step-cut", name: "Step cut"), .init(id: "gem-star-cut", name: "Star cut"),
    .init(id: "gem-velvet", name: "Velvet"), .init(id: "gem-sapphire", name: "Sapphire"), .init(id: "gem-amethyst", name: "Amethyst"),
    .init(id: "gem-diamond", name: "Diamond"), .init(id: "gem-ruby", name: "Ruby"), .init(id: "gem-emerald", name: "Emerald"),
  ]
  static let eclipses: [ISAAppIcon] = [
    .init(id: "eclipse", name: "Eclipse"), .init(id: "eclipse-silver", name: "Silver"), .init(id: "eclipse-crescent", name: "Crescent"),
    .init(id: "eclipse-ring-of-fire", name: "Ring of fire"), .init(id: "eclipse-blue-hour", name: "Blue hour"), .init(id: "eclipse-nebula", name: "Nebula"),
    .init(id: "eclipse-aurora", name: "Aurora"), .init(id: "eclipse-blood-moon", name: "Blood moon"), .init(id: "eclipse-daybreak", name: "Daybreak"),
  ]
  static let all = gems + eclipses
  static let standard = gems[0]

  private static let key = "isaAppIcon"
  private static let queue = DispatchQueue(label: "com.isaplayer.app.icon", qos: .userInitiated)
  /// Counts choices, so of several quick ones only the last is set.
  private static var turn = 0

  static var current: ISAAppIcon {
    let id = UserDefaults.standard.string(forKey: key)
    return all.first { $0.id == id } ?? standard
  }

  static func choose(_ icon: ISAAppIcon) {
    if icon == standard { UserDefaults.standard.removeObject(forKey: key) } else { UserDefaults.standard.set(icon.id, forKey: key) }
    NotificationCenter.default.post(name: .isaAppIconChanged, object: nil)
    apply(icon)
  }

  /// After the launch: puts the chosen icon back if an update took it away.
  static func applySaved() {
    let icon = current
    if (icon != standard) != hasCustomIcon { apply(icon) }
  }

  /// A custom icon is a hidden file with this name inside the app.
  private static var hasCustomIcon: Bool { FileManager.default.fileExists(atPath: Bundle.main.bundlePath + "/Icon\r") }

  private static func apply(_ icon: ISAAppIcon) {
    turn += 1
    let mine = turn
    queue.async {
      let image = icon == standard ? nil : icon.image(size: 512)
      DispatchQueue.main.async {
        guard mine == turn else { return }
        if icon != standard, image == nil { Logger.log("App icon \(icon.id) could not be drawn", level: .error); return }
        if !NSWorkspace.shared.setIcon(image, forFile: Bundle.main.bundlePath, options: []) {
          Logger.log("The app icon could not be saved on the app; it shows until ISA Player quits", level: .warning)
        }
        // The Dock keeps the picture it has for an open app, so it is told as well.
        NSApp.applicationIconImage = image
      }
    }
  }

  // MARK: Drawing

  /// Draws the pictures for the Settings page away from the main thread.
  func thumbnail(size: CGFloat, done: @escaping (NSImage?) -> Void) {
    ISAAppIcon.queue.async {
      let i = image(size: size)
      DispatchQueue.main.async { done(i) }
    }
  }

  /// The finished icon at 1x and 2x, on the grid Mac icons use (the shape fills 824 of 1024).
  func image(size: CGFloat) -> NSImage? {
    guard let url = Bundle.main.url(forResource: id, withExtension: "svg", subdirectory: "AppIcons"), let art = NSImage(contentsOf: url) else { return nil }
    let out = NSImage(size: NSSize(width: size, height: size))
    for scale in [2, 1] as [CGFloat] {
      let px = Int(size * scale)
      guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                       isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)?.retagging(with: .sRGB),
            let g = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
      rep.size = out.size
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = g
      draw(art, in: g.cgContext, k: size / 1024)
      NSGraphicsContext.restoreGraphicsState()
      out.addRepresentation(rep)
    }
    return out
  }

  private func draw(_ art: NSImage, in c: CGContext, k: CGFloat) {
    let r = CGRect(x: 100 * k, y: 100 * k, width: 824 * k, height: 824 * k), shape = ISAAppIcon.shape(in: r)
    c.interpolationQuality = .high
    c.saveGState()
    // Shadows are measured in pixels, not points.
    let px = abs(c.userSpaceToDeviceSpaceTransform.d)
    c.setShadow(offset: CGSize(width: 0, height: -10 * k * px), blur: 24 * k * px, color: CGColor(gray: 0, alpha: 0.3))
    c.addPath(shape)
    c.setFillColor(CGColor(gray: 0, alpha: 1))
    c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(shape)
    c.clip()
    art.draw(in: r)
    // The light macOS puts on the edge of its own icons.
    let colours = [0.5, 0.06, 0.04, 0.25].map { CGColor(gray: 1, alpha: $0) } as CFArray
    if let light = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.genericGrayGamma2_2), colors: colours, locations: [0, 0.35, 0.8, 1]) {
      c.addPath(shape)
      c.setLineWidth(6 * k)
      c.replacePathWithStrokedPath()
      c.clip()
      c.drawLinearGradient(light, start: CGPoint(x: 0, y: r.maxY), end: CGPoint(x: 0, y: r.minY), options: [])
    }
    c.restoreGState()
  }

  /// The rounded square of Mac icons: its corners start earlier than a plain arc and ease in.
  private static func shape(in r: CGRect) -> CGPath {
    let a = r.width * 0.2448, c = a * 0.346, p = CGMutablePath()
    p.move(to: CGPoint(x: r.minX + a, y: r.minY))
    p.addLine(to: CGPoint(x: r.maxX - a, y: r.minY))
    p.addCurve(to: CGPoint(x: r.maxX, y: r.minY + a), control1: CGPoint(x: r.maxX - c, y: r.minY), control2: CGPoint(x: r.maxX, y: r.minY + c))
    p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - a))
    p.addCurve(to: CGPoint(x: r.maxX - a, y: r.maxY), control1: CGPoint(x: r.maxX, y: r.maxY - c), control2: CGPoint(x: r.maxX - c, y: r.maxY))
    p.addLine(to: CGPoint(x: r.minX + a, y: r.maxY))
    p.addCurve(to: CGPoint(x: r.minX, y: r.maxY - a), control1: CGPoint(x: r.minX + c, y: r.maxY), control2: CGPoint(x: r.minX, y: r.maxY - c))
    p.addLine(to: CGPoint(x: r.minX, y: r.minY + a))
    p.addCurve(to: CGPoint(x: r.minX + a, y: r.minY), control1: CGPoint(x: r.minX, y: r.minY + c), control2: CGPoint(x: r.minX + c, y: r.minY))
    p.closeSubpath()
    return p
  }
}
