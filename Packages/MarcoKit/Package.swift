// swift-tools-version: 6.2
import PackageDescription

// Marco's modules. Apple frameworks only: no third-party runtime dependencies.
let package = Package(
  name: "MarcoKit",
  platforms: [.iOS("27.0"), .macOS("27.0")],
  products: [
    .library(name: "Catalogue", targets: ["Catalogue"]),
    .library(name: "LocationEngine", targets: ["LocationEngine"]),
    .library(name: "PhotoScanner", targets: ["PhotoScanner"]),
    .library(name: "Collection", targets: ["Collection"]),
    .library(name: "PassportUI", targets: ["PassportUI"]),
    .library(name: "DevTools", targets: ["DevTools"]),
  ],
  targets: [
    .target(name: "Catalogue", resources: [.process("Resources")]),
    .target(name: "LocationEngine", dependencies: ["Catalogue"]),
    .target(name: "PhotoScanner", dependencies: ["Catalogue"]),
    .target(name: "Collection", dependencies: ["Catalogue"]),
    .target(name: "PassportUI", dependencies: ["Catalogue", "Collection"]),
    .target(name: "DevTools", dependencies: ["Catalogue", "LocationEngine", "PassportUI"]),

    .testTarget(name: "CatalogueTests", dependencies: ["Catalogue"]),
    .testTarget(name: "LocationEngineTests", dependencies: ["LocationEngine"]),
    .testTarget(name: "PhotoScannerTests", dependencies: ["PhotoScanner"], resources: [.copy("Fixtures")]),
    .testTarget(name: "CollectionTests", dependencies: ["Collection"]),
    .testTarget(name: "DevToolsTests", dependencies: ["DevTools", "LocationEngine"]),
    .testTarget(name: "PassportUITests", dependencies: ["PassportUI", "Catalogue", "Collection"]),
  ]
)
