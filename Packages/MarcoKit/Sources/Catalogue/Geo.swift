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

/// One or more closed polygons, such as a country made of several islands.
public struct GeoShape: Codable, Hashable, Sendable {
  /// Each polygon is a ring of points; the last point joins back to the first.
  public var polygons: [[Coordinate]]

  public init(polygons: [[Coordinate]]) {
    self.polygons = polygons
  }

  public func contains(_ point: Coordinate) -> Bool {
    polygons.contains { Self.ring($0, contains: point) }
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
