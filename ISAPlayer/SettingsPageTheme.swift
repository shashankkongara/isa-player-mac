//
//  SettingsPageTheme.swift
//  ISA Player
//
//  Settings > Character Themes (the page itself is ISAThemeStudio).
//

import Cocoa

final class SettingsPageTheme: SettingsPage {
  override var identifier: String { "theme" }
  override var title: String { "Character Themes" }
  override var image: NSImage { .sf("flame", withConfiguration: symbolConfiguration)! }
  override var localizationTable: String { "SettingsUILocalizable" }
  override var showSubSections: Bool { false }
  static func open() {
    SettingsWindow.default.show()
    SettingsWindow.default.navigateTo(page: "theme")
  }
  override func content() -> [SettingsSection] { sections { section { ISAThemeStudioContainer() } } }
}

private final class ISAThemeStudioContainer: SettingsContainer {
  lazy var itemID = SettingsContainerUUID.next()
  func makeView() -> NSView {
    let v = SettingsView(tag: itemID), s = ISAThemeStudio()
    v.translatesAutoresizingMaskIntoConstraints = false
    v.addSubview(s)
    let fill = s.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 14)
    fill.priority = .init(480)
    NSLayoutConstraint.activate([
      s.topAnchor.constraint(equalTo: v.topAnchor, constant: 2), s.bottomAnchor.constraint(equalTo: v.bottomAnchor, constant: -10),
      s.centerXAnchor.constraint(equalTo: v.centerXAnchor), s.widthAnchor.constraint(lessThanOrEqualToConstant: 1400),
      s.leadingAnchor.constraint(greaterThanOrEqualTo: v.leadingAnchor, constant: 14), fill,
    ])
    return v
  }
  func registerSearchEntry(context: SettingsSearch.Context) {
    for name in ["Character themes", "Ghost Rider", "Doom", "Iron Man", "Armour finish", "Arc reactor", "Button effects", "Timeline fire", "Smoke and embers", "Rotor spin", "Saved looks", "Reduce motion", "Theme presets"] {
      context.add(itemID, name, isMain: true)
    }
  }
}
