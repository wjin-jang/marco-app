import Catalogue
import Foundation
import Testing

@testable import DevTools
@testable import LocationEngine

@Suite("Trip recorder")
struct TripRecorderTests {
  let fixes = [
    LocationFix(
      coordinate: Coordinate(latitude: 51.5007, longitude: -0.1246),
      horizontalAccuracy: 8,
      timestamp: Date(timeIntervalSince1970: 1_800_000_000)
    ),
    LocationFix(
      coordinate: Coordinate(latitude: 51.5055, longitude: -0.0754),
      horizontalAccuracy: 65,
      timestamp: Date(timeIntervalSince1970: 1_800_000_030)
    ),
  ]

  @Test("CSV lines round-trip, keeping accuracy, and a line cut short by a crash is skipped")
  func csvRoundTrip() {
    let text = ([TripRecording.header] + fixes.map(TripRecording.line(for:)) + ["1800000060.000,51.50"])
      .joined(separator: "\n")
    let read = TripRecording.fixes(fromCSV: text)
    #expect(read == fixes)
  }

  @Test("The GPX copy reads back through the GPX parser with the same points and times")
  func gpxRoundTrip() throws {
    let gpx = TripRecording.gpx(from: fixes, name: "Walk <test> & more")
    let read = try GPXParser.fixes(from: Data(gpx.utf8))
    #expect(read.map(\.coordinate) == fixes.map(\.coordinate))
    #expect(read.map(\.timestamp) == fixes.map(\.timestamp))
  }

  @Test("Records only real location fixes, never the simulator, and writes a GPX copy on stop")
  @MainActor
  func recordsLiveFixesOnly() throws {
    let folder = URL.temporaryDirectory.appending(path: "marco-recorder-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let engine = LocationEngine(catalogue: try Catalogue.bundled())
    let recorder = TripRecorder(folder: folder)
    recorder.attach(to: engine)

    recorder.start()
    engine.ingest(fixes[0], isLive: true)
    engine.ingest(fixes[1])  // a simulator teleport: not recorded
    #expect(recorder.fixesThisRecording == 1)
    recorder.stop()

    let recording = try #require(recorder.recordings.first)
    #expect(try recorder.fixes(in: recording) == [fixes[0]])
    #expect(FileManager.default.fileExists(atPath: recording.gpxURL.path(percentEncoded: false)))
  }
}
