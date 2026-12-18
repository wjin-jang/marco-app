import Foundation

extension Catalogue {
  /// The catalogue bundled with this build, with country outlines attached.
  public static func bundled() throws -> Catalogue {
    guard let url = Bundle.module.url(forResource: "catalogue", withExtension: "json") else {
      throw CocoaError(.fileNoSuchFile)
    }
    return try load(from: url)
  }

  /// Loads a catalogue file. Country outlines come from a `boundaries.json` next to it if there is
  /// one (the authoring app opening the repo checkout), otherwise from the bundled copy.
  public static func load(from url: URL) throws -> Catalogue {
    let sibling = url.deletingLastPathComponent().appending(path: CountryBoundaries.fileName)
    let boundaries =
      FileManager.default.fileExists(atPath: sibling.path(percentEncoded: false))
      ? try CountryBoundaries.load(from: sibling)
      : try CountryBoundaries.bundled()
    return try decode(Data(contentsOf: url), boundaries: boundaries)
  }

  /// Decodes catalogue JSON and attaches country outlines (the bundled ones unless given).
  public static func decode(_ data: Data, boundaries: CountryBoundaries? = nil) throws -> Catalogue {
    var catalogue = try JSONDecoder().decode(Catalogue.self, from: data)
    catalogue.attach(try boundaries ?? CountryBoundaries.bundled())
    return catalogue
  }

  /// Fills in each country's outline. Countries missing from `boundaries` keep an empty outline,
  /// which validation reports.
  public mutating func attach(_ boundaries: CountryBoundaries) {
    for index in countries.indices {
      countries[index].boundary = boundaries.shape(for: countries[index].code) ?? GeoShape(polygons: [])
    }
  }

  /// Stable, diff-friendly JSON so catalogue changes review well in pull requests.
  /// Country outlines are not included: they live in `boundaries.json`.
  public func encoded() throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    var data = try encoder.encode(self)
    data.append(0x0A)
    return data
  }

  public func write(to url: URL) throws {
    try encoded().write(to: url, options: .atomic)
  }

  /// A handmade art file (stamp, illustration or model) bundled with the catalogue, if it exists.
  /// Files go in `Sources/Catalogue/Resources/Art/`.
  public static func artURL(named fileName: String) -> URL? {
    Bundle.module.url(forResource: fileName, withExtension: nil)
  }
}

/// Country outlines from Natural Earth's 1:10m Admin 0 Countries (public domain).
///
/// `boundaries.json` holds only the countries Marco has added. Regenerate it with
/// `scripts/import-boundaries.py` when a country is added.
public struct CountryBoundaries: Sendable {
  public static let fileName = "boundaries.json"

  /// Rings of points per ISO country code.
  public let shapes: [String: GeoShape]

  public init(shapes: [String: GeoShape]) {
    self.shapes = shapes
  }

  public func shape(for code: String) -> GeoShape? {
    shapes[code]
  }

  public static func bundled() throws -> CountryBoundaries {
    guard let url = Bundle.module.url(forResource: "boundaries", withExtension: "json") else {
      throw CocoaError(.fileNoSuchFile)
    }
    return try load(from: url)
  }

  public static func load(from url: URL) throws -> CountryBoundaries {
    try decode(Data(contentsOf: url))
  }

  /// The file format: `{"countries": {"GB": [[[longitude, latitude], ...], ...]}}`, GeoJSON's
  /// longitude-first order, one list per ring.
  public static func decode(_ data: Data) throws -> CountryBoundaries {
    struct File: Decodable {
      var countries: [String: [[[Double]]]]
    }
    let file = try JSONDecoder().decode(File.self, from: data)
    var shapes: [String: GeoShape] = [:]
    for (code, rings) in file.countries {
      shapes[code] = GeoShape(
        polygons: rings.map { ring in
          ring.compactMap { point in
            point.count >= 2 ? Coordinate(latitude: point[1], longitude: point[0]) : nil
          }
        }
      )
    }
    return CountryBoundaries(shapes: shapes)
  }
}
