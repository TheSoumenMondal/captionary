// swift-tools-version: 6.4
import PackageDescription

let package = Package(
  name: "Captionary", platforms: [.macOS("27.0")],
  products: [.executable(name: "Captionary", targets: ["CaptionaryApp"])],
  targets: [
    .binaryTarget(
      name: "Sparkle",
      url:
        "https://github.com/sparkle-project/Sparkle/releases/download/2.11.1/Sparkle-for-Swift-Package-Manager.zip",
      checksum: "a2117a9371eae8058cee212525e16c0613b553ab068e66e70642e3b0a3ef9628"),
    .target(name: "CaptionaryCore"),
    .executableTarget(name: "CaptionaryApp", dependencies: ["CaptionaryCore", "Sparkle"]),
    .executableTarget(name: "CaptionaryTests", dependencies: ["CaptionaryCore"]),
  ])
