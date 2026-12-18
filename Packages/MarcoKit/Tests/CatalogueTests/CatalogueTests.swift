import Foundation
import Testing

@testable import Catalogue

@Suite("Catalogue")
struct CatalogueTests {
  let catalogue = try! Catalogue.bundled()

  @Test("Bundled catalogue loads and has no validation errors")
  func bundledCatalogueIsValid() {
    #expect(!catalogue.collectibles.isEmpty)
    let errors = CatalogueValidator().validate(catalogue).filter { $0.severity == .error }
    #expect(errors.isEmpty, "\(errors)")
  }

  @Test("Encoding round-trips and is stable")
  func roundTrip() throws {
    let data = try catalogue.encoded()
    let decoded = try Catalogue.decode(data)
    #expect(decoded == catalogue)
    #expect(try decoded.encoded() == data)
  }

  @Test(
    "Country lookup from placeholder outlines",
    arguments: [
      ("London", 51.5074, -0.1278, "GB"),
      ("Heathrow", 51.4700, -0.4543, "GB"),
      ("Edinburgh", 55.9533, -3.1883, "GB"),
      ("Belfast", 54.5973, -5.9301, "GB"),
      ("Folkestone", 51.0950, 1.1300, "GB"),
      ("Calais", 50.9300, 1.8000, "FR"),
      ("Paris", 48.8566, 2.3522, "FR"),
      ("Lyon", 45.7640, 4.8357, "FR"),
    ]
  )
  func countryLookup(place: String, latitude: Double, longitude: Double, code: String) {
    let locator = CountryLocator(countries: catalogue.countries)
    #expect(locator.country(at: Coordinate(latitude: latitude, longitude: longitude))?.code == code, "\(place)")
  }

  @Test("Mid-Channel and New York are in no known country")
  func noCountry() {
    let locator = CountryLocator(countries: catalogue.countries)
    #expect(locator.country(at: Coordinate(latitude: 50.5, longitude: 0.5)) == nil)
    #expect(locator.country(at: Coordinate(latitude: 40.7128, longitude: -74.0060)) == nil)
  }

  @Test("Distance between Big Ben and Tower Bridge is about 3.4 km")
  func distance() {
    let bigBen = Coordinate(latitude: 51.5007, longitude: -0.1246)
    let towerBridge = Coordinate(latitude: 51.5055, longitude: -0.0754)
    #expect(abs(bigBen.distance(to: towerBridge) - 3_440) < 100)
  }

  @Test("Spatial grid returns the same nearest items as a brute-force sort")
  func nearestMatchesBruteForce() {
    var items: [Collectible] = []
    var generator = SeededGenerator(seed: 42)
    for index in 0..<500 {
      let lat = 51.3 + Double.random(in: 0..<0.4, using: &generator)
      let lon = -0.5 + Double.random(in: 0..<0.7, using: &generator)
      items.append(.fixture(id: "item-\(index)", latitude: lat, longitude: lon))
    }
    let grid = SpatialGrid(collectibles: items)
    for _ in 0..<20 {
      let point = Coordinate(
        latitude: 51.2 + Double.random(in: 0..<0.6, using: &generator),
        longitude: -0.7 + Double.random(in: 0..<1.0, using: &generator)
      )
      let expected = items.sorted { $0.center.distance(to: point) < $1.center.distance(to: point) }.prefix(19)
      #expect(grid.nearest(19, to: point).map(\.id) == expected.map(\.id))
    }
  }

  @Test("Validator catches overlaps, bad radii, missing text and unknown cities")
  func validatorCatchesProblems() {
    var bad = catalogue
    bad.collectibles = [
      .fixture(id: "a", latitude: 51.5007, longitude: -0.1246),
      .fixture(id: "b", latitude: 51.5008, longitude: -0.1246),
      .fixture(id: "c", latitude: 51.52, longitude: -0.12, radius: 5_000),
      .fixture(id: "d", latitude: 51.53, longitude: -0.12, summary: ""),
      .fixture(id: "e", latitude: 51.54, longitude: -0.12, city: "atlantis"),
      .fixture(id: "f", latitude: 40.7, longitude: -74.0),
    ]
    let messages = CatalogueValidator().validate(bad).filter { $0.severity == .error }.map(\.description)
    #expect(messages.contains { $0.contains("a: radius overlaps b") })
    #expect(messages.contains { $0.contains("c: radius 5000 m") })
    #expect(messages.contains { $0.contains("d: missing description") })
    #expect(messages.contains { $0.contains("e: unknown city") })
    #expect(messages.contains { $0.contains("f: point is outside its city") })
  }
}

extension Collectible {
  static func fixture(
    id: String,
    latitude: Double,
    longitude: Double,
    radius: Double = 50,
    summary: String = "Test item",
    city: String = "london"
  ) -> Collectible {
    Collectible(
      id: id,
      name: id,
      kind: .pin,
      center: Coordinate(latitude: latitude, longitude: longitude),
      radiusMeters: radius,
      summary: summary,
      rarity: .common,
      cityID: city,
      model: ModelReference(placeholder: .box)
    )
  }
}

/// Deterministic random numbers so property-style tests are reproducible.
struct SeededGenerator: RandomNumberGenerator {
  private var state: UInt64

  init(seed: UInt64) {
    state = seed
  }

  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }
}
