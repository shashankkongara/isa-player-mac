// swift-tools-version: 6.0
// Bake-off: which on-device engine turns Japanese speech into the best English subtitles?
import PackageDescription

let package = Package(
  name: "bakeoff",
  platforms: [.macOS("26.4")],
  dependencies: [
    .package(url: "https://github.com/argmaxinc/WhisperKit.git", exact: "1.1.1"),
  ],
  targets: [
    .executableTarget(
      name: "bakeoff",
      dependencies: [.product(name: "WhisperKit", package: "WhisperKit")],
      swiftSettings: [.swiftLanguageMode(.v5)]
    ),
  ]
)
