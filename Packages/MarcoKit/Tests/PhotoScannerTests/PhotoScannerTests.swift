import Catalogue
import Foundation
import Testing

@testable import PhotoScanner

/// The shape of `Fixtures/photo-fixtures.json`.
private struct FixtureFile: Decodable {
  struct Photo: Decodable {
    var id: String
    var latitude: Double
    var longitude: Double
    var takenAt: Date
  }

  var photos: [Photo]
}

/// Photo fixtures: known places and dates from `Fixtures/photo-fixtures.json`. No real library
/// and no pixels.
struct FixturePhotos: PhotoMetadataSource {
  var all: [PhotoLocationRecord]

  func records(takenAfter date: Date?) async throws -> [PhotoLocationRecord] {
    all.filter { record in date.map { record.takenAt > $0 } ?? true }
  }

  static func bundled() throws -> FixturePhotos {
    guard let url = Bundle.module.url(forResource: "photo-fixtures", withExtension: "json", subdirectory: "Fixtures")
    else { throw CocoaError(.fileNoSuchFile) }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let file = try decoder.decode(FixtureFile.self, from: Data(contentsOf: url))
    return FixturePhotos(
      all: file.photos.map {
        PhotoLocationRecord(
          assetID: $0.id,
          coordinate: Coordinate(latitude: $0.latitude, longitude: $0.longitude),
          takenAt: $0.takenAt
        )
      }
    )
  }

  static func date(_ text: String) -> Date {
    (try? Date(text, strategy: .iso8601)) ?? .distantPast
  }
}

@Suite("Photo scanner")
struct PhotoScannerTests {
  let scanner = PhotoScanner(catalogue: try! Catalogue.bundled())

  @Test("Photos inside a collectible's radius award it, dated to the earliest photo")
  func finds() async throws {
    let records = try await FixturePhotos.bundled().records(takenAfter: nil)
    let finds = scanner.finds(in: records)
    #expect(finds.map(\.collectibleID) == ["big-ben", "tower-bridge", "camden-market"])
    #expect(finds.first?.assetID == "p01")
    #expect(finds.first?.takenAt == FixturePhotos.date("2026-04-04T10:00:00Z"))
  }

  @Test("Backfill estimates country stays from first and last photo, skipping unknown places")
  func countryStays() async throws {
    let stays = scanner.countryStays(in: try await FixturePhotos.bundled().records(takenAfter: nil))
    #expect(stays.map(\.countryCode) == ["GB", "FR", "GB"])
    #expect(stays[0].departure == FixturePhotos.date("2026-04-04T10:20:00Z"))
    #expect(stays[1].arrival == FixturePhotos.date("2026-05-01T14:00:00Z"))
    #expect(stays[1].departure == FixturePhotos.date("2026-05-04T18:00:00Z"))
    #expect(stays[2].arrival == FixturePhotos.date("2026-07-01T09:00:00Z"))
  }

  @Test("Only photos taken after the last scan are read again")
  func incremental() async throws {
    let records = try await FixturePhotos.bundled().records(takenAfter: FixturePhotos.date("2026-06-30T00:00:00Z"))
    #expect(records.map(\.assetID) == ["p08", "p09", "p10"])
  }
}
