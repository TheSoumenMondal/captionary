// swift-tools-version: 6.4
import PackageDescription

let package = Package(
  name: "Captionary", platforms: [.macOS("27.0")],
  products: [.executable(name: "Captionary", targets: ["CaptionaryApp"])],
  targets: [
    .target(name: "CaptionaryCore"),
    .executableTarget(name: "CaptionaryApp", dependencies: ["CaptionaryCore"]),
    .executableTarget(name: "CaptionaryTests", dependencies: ["CaptionaryCore"]),
  ])
