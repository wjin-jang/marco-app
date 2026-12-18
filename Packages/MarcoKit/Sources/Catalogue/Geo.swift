import Foundation

/// A point on Earth in degrees (WGS 84).
public struct Coordinate: Codable, Hashable, Sendable {
  public var latitude: Double
  public var longitude: Double

  public init(latitude: Double, longitude: Double) {
    self.latitude = latitude
    self.longitude = longitude
  }

  /// Great-circle distance in metres (haversine).
  public func distance(to other: Coordinate) -> Double {
    let earthRadius = 6_371_000.0
    let lat1 = latitude * .pi / 180
    let lat2 = other.latitude * .pi / 180
    let dLat = lat2 - lat1
    let dLon = (other.longitude - longitude) * .pi / 180
    let a = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
    return 2 * earthRadius * atan2(a.squareRoot(), (1 - a).squareRoot())
  }

  /// Linear interpolation in degrees. Good enough for simulated trips.
  public func interpolated(to other: Coordinate, fraction: Double) -> Coordinate {
    Coordinate(
      latitude: latitude + (other.latitude - latitude) * fraction,
      longitude: longitude + (other.longitude - longitude) * fraction
    )
  }
}

/// A country's outline: one or more closed rings, such as a mainland, islands and lakes.
///
/// Uses the even-odd rule across all rings, so a point inside an island is inside the shape
/// and a point inside a hole (a ring within a ring) is not.
public struct GeoShape: Hashable, Sendable {
  /// Each ring is a list of points; the last point joins back to the first.
  public let polygons: [[Coordinate]]
  /// One bounding box per ring, so most rings are skipped without walking their points.
  private let bounds: [Bounds]

  private struct Bounds: Hashable, Sendable {
    var minLatitude: Double
    var maxLatitude: Double
    var minLongitude: Double
    var maxLongitude: Double

    init(_ ring: [Coordinate]) {
      minLatitude = ring.map(\.latitude).min() ?? 0
      maxLatitude = ring.map(\.latitude).max() ?? 0
      minLongitude = ring.map(\.longitude).min() ?? 0
      maxLongitude = ring.map(\.longitude).max() ?? 0
    }

    func contains(_ point: Coordinate) -> Bool {
      (minLatitude...maxLatitude).contains(point.latitude)
        && (minLongitude...maxLongitude).contains(point.longitude)
    }
  }

  public init(polygons: [[Coordinate]]) {
    self.polygons = polygons
    self.bounds = polygons.map(Bounds.init)
  }

  public var isEmpty: Bool { polygons.isEmpty }

  public func contains(_ point: Coordinate) -> Bool {
    var inside = false
    for (ring, box) in zip(polygons, bounds) where box.contains(point) && Self.ring(ring, contains: point) {
      inside.toggle()
    }
    return inside
  }

  /// Even-odd ray casting, treating longitude as x and latitude as y.
  private static func ring(_ ring: [Coordinate], contains point: Coordinate) -> Bool {
    guard ring.count >= 3 else { return false }
    var inside = false
    var j = ring.count - 1
    for i in ring.indices {
      let a = ring[i]
      let b = ring[j]
      if (a.latitude > point.latitude) != (b.latitude > point.latitude) {
        let crossing =
          (b.longitude - a.longitude) * (point.latitude - a.latitude) / (b.latitude - a.latitude) + a.longitude
        if point.longitude < crossing { inside.toggle() }
      }
      j = i
    }
    return inside
  }
}
