//
//  ISAAppIcon.swift
//  ISA Player
//
//  The app icons the user can choose from (Settings > App Icon). The artwork is ISAPlayer/AppIcons/<id>.svg, a full square made by
//  isa-lab/app-icons/make.py; the shape, edge light and shadow of a Mac icon are added here. Each icon keeps the user's own changes
//  to it (ISAIconStyle, `isaAppIconStyle.<id>`); ISAIconArt applies them and ISAIconMotion moves the icon in the Dock.
//
//  The Gem is the icon the app is built with, so choosing it unchanged only takes the custom icon away. Any other choice is set on the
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

  static var current: ISAAppIcon {
    let id = UserDefaults.standard.string(forKey: key)
    return all.first { $0.id == id } ?? standard
  }

  static func choose(_ icon: ISAAppIcon) {
    if icon == standard { UserDefaults.standard.removeObject(forKey: key) } else { UserDefaults.standard.set(icon.id, forKey: key) }
    changed()
  }

  // MARK: The user's changes

  private static var styles: [String: ISAIconStyle] = [:]
  private var styleKey: String { "isaAppIconStyle.\(id)" }

  var style: ISAIconStyle {
    if let s = ISAAppIcon.styles[id] { return s }
    let s = UserDefaults.standard.string(forKey: styleKey).flatMap { try? JSONDecoder().decode(ISAIconStyle.self, from: Data($0.utf8)) } ?? ISAIconStyle()
    ISAAppIcon.styles[id] = s
    return s
  }

  func edit(_ change: (inout ISAIconStyle) -> Void) {
    var s = style
    change(&s)
    guard s != style else { return }
    ISAAppIcon.styles[id] = s
    if s == ISAIconStyle() { UserDefaults.standard.removeObject(forKey: styleKey) }
    else if let d = try? JSONEncoder().encode(s) { UserDefaults.standard.set(String(decoding: d, as: UTF8.self), forKey: styleKey) }
    ISAAppIcon.changed()
  }

  // MARK: Setting it

  private static var later: Timer?
  private static func changed() {
    NotificationCenter.default.post(name: .isaAppIconChanged, object: nil)
    // A slider sends many changes: the Dock and Finder get the last one.
    later?.invalidate()
    let t = Timer(timeInterval: 0.35, repeats: false) { _ in
      apply()
      ISAIconMotion.shared.update()
    }
    RunLoop.main.add(t, forMode: .common)
    later = t
  }

  /// Nothing to set: the app was built with this icon.
  private static var isBuiltIn: Bool { current == standard && current.style.still == ISAIconStyle() }

  /// After the launch: puts the chosen icon back if an update took it away, and starts its animation.
  static func applySaved() {
    if isBuiltIn == hasCustomIcon { apply() }
    ISAIconMotion.shared.update()
    ISAIconMotion.shared.moment()
  }

  /// A custom icon is a hidden file with this name inside the app.
  private static var hasCustomIcon: Bool { FileManager.default.fileExists(atPath: Bundle.main.bundlePath + "/Icon\r") }

  private static func apply() {
    let icon = current, image = isBuiltIn ? nil : icon.image(size: 512, style: icon.style.still)
    if !isBuiltIn, image == nil { Logger.log("App icon \(icon.id) could not be drawn", level: .error); return }
    if !NSWorkspace.shared.setIcon(image, forFile: Bundle.main.bundlePath, options: []) {
      Logger.log("The app icon could not be saved on the app; it shows until ISA Player quits", level: .warning)
    }
    // The Dock keeps the picture it has for an open app, so it is told as well.
    NSApp.applicationIconImage = image
  }

  // MARK: Drawing

  // Main thread only: drawn on another thread while the playback bar was on screen, icons got stray pixels and bands in them.

  /// Draws a picture for the Settings page a moment later, so the page itself opens at once.
  func thumbnail(size: CGFloat, done: @escaping (NSImage?) -> Void) {
    let s = style.still
    DispatchQueue.main.async { done(image(size: size, style: s)) }
  }

  /// The finished icon at 1x and 2x, on the grid Mac icons use (the shape fills 824 of 1024).
  func image(size: CGFloat, style: ISAIconStyle) -> NSImage? {
    guard let art = ISAIconArt(id: id), let drawing = NSImage(data: Data(art.svg(style).utf8)) else { return nil }
    let out = NSImage(size: NSSize(width: size, height: size))
    for px in [Int(size * 2), Int(size)] {
      guard let rep = ISAAppIcon.bitmap(drawing, pixels: px) else { return nil }
      rep.size = out.size
      out.addRepresentation(rep)
    }
    return out
  }

  /// One step of an animation.
  static func picture(_ art: ISAIconArt, _ style: ISAIconStyle, phase: Double, pixels: Int) -> NSImage? {
    guard let drawing = NSImage(data: Data(art.svg(style, phase: phase).utf8)), let rep = bitmap(drawing, pixels: pixels) else { return nil }
    let out = NSImage(size: NSSize(width: pixels / 2, height: pixels / 2))
    rep.size = out.size
    out.addRepresentation(rep)
    return out
  }

  private static func bitmap(_ drawing: NSImage, pixels px: Int) -> NSBitmapImageRep? {
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                     isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)?.retagging(with: .sRGB),
          let g = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = g
    draw(drawing, in: g.cgContext, k: CGFloat(px) / 1024)
    NSGraphicsContext.restoreGraphicsState()
    return rep
  }

  /// `k`: pixels for each of the 1024 units.
  private static func draw(_ art: NSImage, in c: CGContext, k: CGFloat) {
    let r = CGRect(x: 100 * k, y: 100 * k, width: 824 * k, height: 824 * k), shape = shape(in: r)
    c.interpolationQuality = .high
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -10 * k), blur: 24 * k, color: CGColor(gray: 0, alpha: 0.3))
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
