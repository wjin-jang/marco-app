import Catalogue
import Foundation
import Testing

@testable import DevTools
@testable import LocationEngine

@Suite("Location simulator")
struct SimulatorTests {
  let catalogue = try! Catalogue.bundled()

  /// Milestone 1: a fake trip crosses a border and the log shows the arrival.
  @Test("London to Paris trip crosses the border and collects Big Ben")
  @MainActor
  func londonToParis() async {
    let engine = LocationEngine(catalogue: catalogue)
    for fix in SimulatedTrip.londonToParis.fixes() { engine.ingest(fix) }
    let messages = engine.log.map(\.message)

    #expect(messages.first == "Arrived in United Kingdom")
    #expect(messages.contains("Collected Big Ben"))
    let departed = messages.firstIndex(of: "Departed United Kingdom")
    let arrived = messages.firstIndex(of: "Arrived in France")
    #expect(departed != nil && arrived != nil)
    if let departed, let arrived { #expect(departed < arrived) }
    #expect(engine.currentCountry == "FR")
  }

  @Test("The replay source drives the engine the same way as direct ingestion")
  @MainActor
  func replaySource() async {
    let engine = LocationEngine(catalogue: catalogue)
    let fixes = SimulatedTrip.londonLandmarksWalk.fixes()
    engine.start(ReplayLocationSource(fixes: fixes))
    while engine.isRunning { await Task.yield() }
    let collected = engine.log.compactMap { entry -> String? in
      if case .visitConfirmed(let id, _) = entry.event { id } else { nil }
    }
    #expect(collected == ["buckingham-palace", "big-ben", "st-pauls", "tower-of-london", "tower-bridge"])
  }

  @Test("Teleporting to every collectible collects each one")
  @MainActor
  func teleportCollectsEverything() {
    let engine = LocationEngine(catalogue: catalogue)
    let simulator = LocationSimulator(engine: engine)
    for item in catalogue.collectibles { simulator.teleport(to: item) }
    let collected = Set(
      engine.log.compactMap { entry -> String? in
        if case .visitConfirmed(let id, _) = entry.event { id } else { nil }
      })
    #expect(collected == Set(catalogue.collectibles.map(\.id)))
  }

  @Test("GPX waypoints and track points parse, with times")
  func gpx() throws {
    let gpx = """
      <?xml version="1.0"?>
      <gpx version="1.1" creator="Marco">
        <wpt lat="51.5007" lon="-0.1246"><name>Big Ben</name><time>2026-01-01T10:00:00Z</time></wpt>
        <wpt lat="51.5055" lon="-0.0754"><name>Tower Bridge</name><time>2026-01-01T10:45:00Z</time></wpt>
      </gpx>
      """
    let fixes = try GPXParser.fixes(from: Data(gpx.utf8))
    #expect(fixes.count == 2)
    #expect(fixes[0].coordinate == Coordinate(latitude: 51.5007, longitude: -0.1246))
    #expect(fixes[1].timestamp.timeIntervalSince(fixes[0].timestamp) == 45 * 60)

    let track = """
      <gpx><trk><trkseg><trkpt lat="1" lon="2"/><trkpt lat="3" lon="4"/></trkseg></trk>
      <wpt lat="9" lon="9"/></gpx>
      """
    let trackFixes = try GPXParser.fixes(from: Data(track.utf8), defaultInterval: 5)
    #expect(trackFixes.map(\.coordinate.latitude) == [1, 3])
    #expect(trackFixes[1].timestamp.timeIntervalSince(trackFixes[0].timestamp) == 5)
  }

  @Test("Bundled Xcode GPX routes parse")
  func bundledRoutes() throws {
    let gpxFolder = URL(filePath: #filePath)
      .deletingLastPathComponent()
      .appending(path: "../../../../App/GPX")
      .standardized
    let files = try FileManager.default.contentsOfDirectory(at: gpxFolder, includingPropertiesForKeys: nil)
      .filter { $0.pathExtension == "gpx" }
    #expect(!files.isEmpty)
    for file in files {
      #expect(try !GPXParser.fixes(from: Data(contentsOf: file)).isEmpty, "\(file.lastPathComponent)")
    }
  }
}
