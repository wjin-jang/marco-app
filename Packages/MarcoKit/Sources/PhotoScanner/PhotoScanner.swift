import Catalogue
import Foundation

/// The only things Marco ever reads from a photo: where and when it was taken.
/// Pixels are never loaded, copied or processed.
public struct PhotoLocationRecord: Hashable, Sendable {
  public var assetID: String
  public var coordinate: Coordinate
  public var takenAt: Date

  public init(assetID: String, coordinate: Coordinate, takenAt: Date) {
    self.assetID = assetID
    self.coordinate = coordinate
    self.takenAt = takenAt
  }
}

/// Where photo metadata comes from: PhotoKit on device, fixtures in tests.
public protocol PhotoMetadataSource: Sendable {
  func records(takenAfter date: Date?) async throws -> [PhotoLocationRecord]
}

/// A collectible found through a photo, dated to when the photo was taken.
public struct PhotoFind: Hashable, Sendable {
  public var collectibleID: String
  public var takenAt: Date
  public var assetID: String
}

/// A past stay in a country, estimated from the first and last photo taken there.
public struct CountryStay: Hashable, Sendable {
  public var countryCode: String
  public var arrival: Date
  public var departure: Date
}

public struct PhotoScanner: Sendable {
  public let catalogue: Catalogue
  private let locator: CountryLocator

  public init(catalogue: Catalogue) {
    self.catalogue = catalogue
    self.locator = CountryLocator(countries: catalogue.countries)
  }

  /// Collectibles whose radius contains a photo. The earliest photo wins for each collectible.
  public func finds(in records: [PhotoLocationRecord]) -> [PhotoFind] {
    var earliest: [String: PhotoFind] = [:]
    for record in records {
      for item in catalogue.collectibles where record.coordinate.distance(to: item.center) <= item.radiusMeters {
        if let existing = earliest[item.id], existing.takenAt <= record.takenAt { continue }
        earliest[item.id] = PhotoFind(collectibleID: item.id, takenAt: record.takenAt, assetID: record.assetID)
      }
    }
    return earliest.values.sorted { $0.takenAt < $1.takenAt }
  }

  /// Groups photos into country stays, in date order. A new stay starts whenever the country changes.
  /// Photos outside every known country are skipped.
  public func countryStays(in records: [PhotoLocationRecord]) -> [CountryStay] {
    var stays: [CountryStay] = []
    for record in records.sorted(by: { $0.takenAt < $1.takenAt }) {
      guard let code = locator.country(at: record.coordinate)?.code else { continue }
      if let last = stays.last, last.countryCode == code {
        stays[stays.count - 1].departure = record.takenAt
      } else {
        stays.append(CountryStay(countryCode: code, arrival: record.takenAt, departure: record.takenAt))
      }
    }
    return stays
  }
}
