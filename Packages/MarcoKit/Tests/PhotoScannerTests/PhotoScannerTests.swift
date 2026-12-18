import Catalogue
import Foundation
import Testing

@testable import PhotoScanner

/// Photo fixtures: known places and dates, no real library and no pixels.
struct FixturePhotos: PhotoMetadataSource {
  var all: [PhotoLocationRecord]

  func records(takenAfter date: Date?) async throws -> [PhotoLocationRecord] {
    all.filter { date == nil || $0.takenAt > date! }
  }

  static let day: TimeInterval = 86_400
  static let start = Date(timeIntervalSince1970: 1_700_000_000)

  static func photo(_ id: String, _ lat: Double, _ lon: Double, day offset: Double) -> PhotoLocationRecord {
    PhotoLocationRecord(
      assetID: id,
      coordinate: Coordinate(latitude: lat, longitude: lon),
      takenAt: start + offset * day
    )
  }

  /// London, then Paris, then London again, with a stray photo in New York.
  static let trip = FixturePhotos(all: [
    photo("p1", 51.5007, -0.1246, day: 0),  // at Big Ben
    photo("p2", 51.5100, -0.1300, day: 1),
    photo("p3", 48.8606, 2.3376, day: 3),  // Louvre
    photo("p4", 48.8566, 2.3522, day: 5),
    photo("p5", 40.7128, -74.0060, day: 6),  // not a known country: skipped
    photo("p6", 51.5007, -0.1246, day: 8),  // Big Ben again, later
    photo("p7", 51.5055, -0.0754, day: 9),  // Tower Bridge
  ])
}

@Suite("Photo scanner")
struct PhotoScannerTests {
  let scanner = PhotoScanner(catalogue: try! Catalogue.bundled())

  @Test("Photos inside a collectible's radius award it, dated to the earliest photo")
  func finds() async throws {
    let records = try await FixturePhotos.trip.records(takenAfter: nil)
    let finds = scanner.finds(in: records)
    #expect(finds.map(\.collectibleID) == ["big-ben", "tower-bridge"])
    #expect(finds.first?.assetID == "p1")
  }

  @Test("Backfill estimates country stays from first and last photo")
  func countryStays() async throws {
    let stays = scanner.countryStays(in: try await FixturePhotos.trip.records(takenAfter: nil))
    #expect(stays.map(\.countryCode) == ["GB", "FR", "GB"])
    #expect(stays[1].arrival == FixturePhotos.start + 3 * FixturePhotos.day)
    #expect(stays[1].departure == FixturePhotos.start + 5 * FixturePhotos.day)
  }
}
