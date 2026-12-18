// swift-tools-version: 6.2
import PackageDescription

// Developer tools only. Nothing here ships in the apps.
// `scripts/lint.sh` resolves this package and runs the SwiftLint binary it provides.
let package = Package(
  name: "BuildTools",
  platforms: [.macOS("27.0")],
  dependencies: [
    .package(url: "https://github.com/SimplyDanny/SwiftLintPlugins", exact: "0.65.1")
  ],
  targets: [
    .target(name: "BuildTools", path: "Empty")
  ]
)
