import Foundation

/// Buckets collectibles into a lat/lon grid so nearest-place lookups stay cheap as cities are added.
public struct SpatialGrid: Sendable {
  private let cellDegrees: Double
  private let cells: [Cell: [Collectible]]

  private struct Cell: Hashable, Sendable {
    let x: Int
    let y: Int
  }

  public init(collectibles: [Collectible], cellDegrees: Double = 0.05) {
    self.cellDegrees = cellDegrees
    var cells: [Cell: [Collectible]] = [:]
    for item in collectibles {
      cells[Self.cell(for: item.center, size: cellDegrees), default: []].append(item)
    }
    self.cells = cells
  }

  private static func cell(for point: Coordinate, size: Double) -> Cell {
    Cell(x: Int((point.longitude / size).rounded(.down)), y: Int((point.latitude / size).rounded(.down)))
  }

  /// The `count` collectibles closest to `point`, nearest first.
  /// Searches outward ring by ring and stops once a ring cannot hold anything nearer.
  public func nearest(_ count: Int, to point: Coordinate) -> [Collectible] {
    guard count > 0, !cells.isEmpty else { return [] }
    let origin = Self.cell(for: point, size: cellDegrees)
    let total = cells.values.reduce(0) { $0 + $1.count }
    var found: [(Collectible, Double)] = []
    var ring = 0
    // Anything beyond ring n is at least n cell-widths away. Cells are narrowest east-west,
    // ~111 km per degree scaled by cos(latitude).
    let metresPerRing = cellDegrees * 111_000 * max(cos(point.latitude * .pi / 180), 0.01)
    while found.count < total {
      for cell in Self.ring(ring, around: origin) {
        for item in cells[cell] ?? [] {
          found.append((item, item.center.distance(to: point)))
        }
      }
      found.sort { $0.1 < $1.1 }
      if found.count >= count, let kth = found.prefix(count).last?.1, kth < Double(ring) * metresPerRing {
        break
      }
      ring += 1
      if ring > 4_000 { break }
    }
    return found.prefix(count).map(\.0)
  }

  private static func ring(_ r: Int, around c: Cell) -> [Cell] {
    if r == 0 { return [c] }
    var result: [Cell] = []
    for dx in -r...r {
      result.append(Cell(x: c.x + dx, y: c.y - r))
      result.append(Cell(x: c.x + dx, y: c.y + r))
    }
    for dy in (-r + 1)..<r {
      result.append(Cell(x: c.x - r, y: c.y + dy))
      result.append(Cell(x: c.x + r, y: c.y + dy))
    }
    return result
  }
}

/// Decides which country a point is in, offline, from the catalogue's boundaries.
public struct CountryLocator: Sendable {
  public let countries: [Country]

  public init(countries: [Country]) {
    self.countries = countries
  }

  public func country(at point: Coordinate) -> Country? {
    countries.first { $0.boundary.contains(point) }
  }
}
