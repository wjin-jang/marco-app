import Foundation

/// The kinds of loose 3D collectible that live on a visit page.
/// Stamps and country illustrations belong to ``Country`` instead.
public enum CollectibleKind: String, Codable, Sendable, CaseIterable {
  case pin
  case badge
  case miniature
  case sticker
}

public enum Rarity: String, Codable, Sendable, CaseIterable {
  case common
  case uncommon
  case rare
}

/// The plain primitive drawn until Woojin's handmade model exists.
/// Placeholders are never generated art: only boxes, spheres, cylinders and flat cards.
public enum PlaceholderShape: String, Codable, Sendable, CaseIterable {
  case box
  case sphere
  case cylinder
  case card
}

/// Points at a collectible's handmade 3D model and its physics properties.
public struct ModelReference: Codable, Hashable, Sendable {
  /// File name of the handmade USDZ in the catalogue's art folder. `nil` until it exists.
  public var usdzFile: String?
  public var placeholder: PlaceholderShape
  public var massKilograms: Double

  public init(usdzFile: String? = nil, placeholder: PlaceholderShape, massKilograms: Double = 0.02) {
    self.usdzFile = usdzFile
    self.placeholder = placeholder
    self.massKilograms = massKilograms
  }
}

public struct Collectible: Codable, Hashable, Sendable, Identifiable {
  public var id: String
  public var name: String
  public var kind: CollectibleKind
  public var center: Coordinate
  public var radiusMeters: Double
  /// Short description written by Woojin.
  public var summary: String
  public var rarity: Rarity
  /// The ``City/id`` this collectible launched with.
  public var cityID: String
  public var model: ModelReference
  /// Overrides the default dwell time, e.g. shorter for a bridge seen from the road.
  public var dwellSeconds: Double?

  public init(
    id: String,
    name: String,
    kind: CollectibleKind,
    center: Coordinate,
    radiusMeters: Double,
    summary: String,
    rarity: Rarity,
    cityID: String,
    model: ModelReference,
    dwellSeconds: Double? = nil
  ) {
    self.id = id
    self.name = name
    self.kind = kind
    self.center = center
    self.radiusMeters = radiusMeters
    self.summary = summary
    self.rarity = rarity
    self.cityID = cityID
    self.model = model
    self.dwellSeconds = dwellSeconds
  }
}

public struct City: Codable, Hashable, Sendable, Identifiable {
  public var id: String
  public var name: String
  public var countryCode: String
  public var center: Coordinate
  public var radiusMeters: Double

  public init(id: String, name: String, countryCode: String, center: Coordinate, radiusMeters: Double) {
    self.id = id
    self.name = name
    self.countryCode = countryCode
    self.center = center
    self.radiusMeters = radiusMeters
  }
}

public struct Country: Codable, Hashable, Sendable, Identifiable {
  /// ISO 3166-1 alpha-2 code, e.g. "GB".
  public var code: String
  public var name: String
  /// Outline from Natural Earth. Kept in `boundaries.json`, not in `catalogue.json`, because it is
  /// generated data rather than something Woojin edits; ``Catalogue/attach(_:)`` fills it in on load.
  public var boundary = GeoShape(polygons: [])
  /// File names of Woojin's handmade art. `nil` until drawn.
  public var illustrationFile: String?
  public var arrivalStampFile: String?
  public var departureStampFile: String?

  public var id: String { code }

  private enum CodingKeys: String, CodingKey {
    case code, name, illustrationFile, arrivalStampFile, departureStampFile
  }

  public init(
    code: String,
    name: String,
    boundary: GeoShape = GeoShape(polygons: []),
    illustrationFile: String? = nil,
    arrivalStampFile: String? = nil,
    departureStampFile: String? = nil
  ) {
    self.code = code
    self.name = name
    self.boundary = boundary
    self.illustrationFile = illustrationFile
    self.arrivalStampFile = arrivalStampFile
    self.departureStampFile = departureStampFile
  }
}

/// Everything Marco knows about places. Ships inside the app; never fetched from a server.
public struct Catalogue: Codable, Hashable, Sendable {
  public var version: Int
  public var countries: [Country]
  public var cities: [City]
  public var collectibles: [Collectible]

  public init(version: Int = 1, countries: [Country] = [], cities: [City] = [], collectibles: [Collectible] = []) {
    self.version = version
    self.countries = countries
    self.cities = cities
    self.collectibles = collectibles
  }

  public func collectible(id: String) -> Collectible? {
    collectibles.first { $0.id == id }
  }

  public func city(id: String) -> City? {
    cities.first { $0.id == id }
  }

  public func country(code: String) -> Country? {
    countries.first { $0.code == code }
  }
}
