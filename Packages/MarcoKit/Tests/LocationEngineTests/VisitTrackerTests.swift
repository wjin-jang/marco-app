import Catalogue
import Foundation
import Testing

@testable import LocationEngine

@Suite("Visit tracker")
struct VisitTrackerTests {
  let catalogue = try! Catalogue.bundled()
  let start = Date(timeIntervalSince1970: 1_800_000_000)

  func fix(_ lat: Double, _ lon: Double, after seconds: Double, accuracy: Double = 10) -> LocationFix {
    LocationFix(
      coordinate: Coordinate(latitude: lat, longitude: lon),
      horizontalAccuracy: accuracy,
      timestamp: start + seconds
    )
  }

  @Test("Staying at Big Ben for the dwell time confirms the visit")
  func dwellConfirms() {
    var tracker = VisitTracker(catalogue: catalogue)
    var events: [EngineEvent] = []
    for second in stride(from: 0.0, through: 150, by: 30) {
      events += tracker.handle(fix(51.5007, -0.1246, after: second))
    }
    #expect(events.contains(.enteredCountry(code: "GB", at: start)))
    #expect(events.contains(.regionEntered(collectibleID: "big-ben", at: start)))
    #expect(events.contains(.visitConfirmed(collectibleID: "big-ben", at: start + 120)))
    #expect(events.filter { if case .visitConfirmed = $0 { true } else { false } }.count == 1)
  }

  @Test("Passing straight through does not count")
  func passingThroughIsRejected() {
    var tracker = VisitTracker(catalogue: catalogue)
    var events = tracker.handle(fix(51.5007, -0.1246, after: 0))
    events += tracker.handle(fix(51.5030, -0.1246, after: 30))  // ~250 m north, outside the radius
    #expect(events.contains { if case .visitRejected(collectibleID: "big-ben", _, _) = $0 { true } else { false } })
    #expect(!events.contains { if case .visitConfirmed = $0 { true } else { false } })
  }

  @Test("Inaccurate fixes do not confirm a visit")
  func inaccurateFixesDoNotConfirm() {
    var tracker = VisitTracker(catalogue: catalogue)
    var events: [EngineEvent] = []
    for second in stride(from: 0.0, through: 300, by: 30) {
      events += tracker.handle(fix(51.5007, -0.1246, after: second, accuracy: 200))
    }
    #expect(!events.contains { if case .visitConfirmed = $0 { true } else { false } })
  }

  @Test("A collectible's dwell override applies (Tower Bridge, 30 s)")
  func dwellOverride() {
    var tracker = VisitTracker(catalogue: catalogue)
    var events = tracker.handle(fix(51.5055, -0.0754, after: 0))
    events += tracker.handle(fix(51.5055, -0.0754, after: 30))
    #expect(events.contains(.visitConfirmed(collectibleID: "tower-bridge", at: start + 30)))
  }

  @Test("Geofences never exceed 19 and refresh after moving away")
  func rollingGeofences() {
    var rules = VisitRules()
    rules.geofenceSlots = 3
    var tracker = VisitTracker(catalogue: catalogue, rules: rules)
    _ = tracker.handle(fix(51.5007, -0.1246, after: 0))
    #expect(tracker.monitoredIDs.count == 3)
    #expect(tracker.monitoredIDs.first == "big-ben")
    let events = tracker.handle(fix(51.5055, -0.0754, after: 600))
    #expect(events.contains { if case .geofencesRefreshed = $0 { true } else { false } })
    #expect(tracker.monitoredIDs.first == "tower-bridge")
    #expect(VisitRules().geofenceSlots == 19)
  }

  @Test("Wildly inaccurate fixes are ignored, so they cannot flip the country")
  func badFixIgnored() {
    var tracker = VisitTracker(catalogue: catalogue)
    _ = tracker.handle(fix(51.5, -0.12, after: 0))
    let events = tracker.handle(fix(48.85, 2.35, after: 10, accuracy: 5_000))
    #expect(events.isEmpty)
    #expect(tracker.currentCountry == "GB")
  }
}
