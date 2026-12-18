import Foundation

public struct ValidationIssue: Hashable, Sendable, CustomStringConvertible {
  public enum Severity: String, Sendable {
    case error
    case warning
  }

  public var severity: Severity
  /// The collectible, city or country the issue is about.
  public var subject: String
  public var message: String

  public var description: String { "\(severity.rawValue): \(subject): \(message)" }
}

/// Runs on every catalogue change, in tests, CI and the authoring app.
public struct CatalogueValidator: Sendable {
  public var radiusRange: ClosedRange<Double> = 15...1_000

  public init() {}

  public func validate(_ catalogue: Catalogue) -> [ValidationIssue] {
    var report = Report()
    checkUniqueness(catalogue, &report)
    checkPlaces(catalogue, &report)
    for item in catalogue.collectibles { check(item, in: catalogue, &report) }
    checkOverlaps(catalogue.collectibles, &report)
    return report.issues
  }

  private struct Report {
    var issues: [ValidationIssue] = []

    mutating func error(_ subject: String, _ message: String) {
      issues.append(ValidationIssue(severity: .error, subject: subject, message: message))
    }

    mutating func warning(_ subject: String, _ message: String) {
      issues.append(ValidationIssue(severity: .warning, subject: subject, message: message))
    }
  }

  private func checkUniqueness(_ catalogue: Catalogue, _ report: inout Report) {
    for id in duplicates(catalogue.collectibles.map(\.id)) { report.error(id, "duplicate collectible id") }
    for id in duplicates(catalogue.cities.map(\.id)) { report.error(id, "duplicate city id") }
    for code in duplicates(catalogue.countries.map(\.code)) { report.error(code, "duplicate country code") }
  }

  private func checkPlaces(_ catalogue: Catalogue, _ report: inout Report) {
    for city in catalogue.cities where catalogue.country(code: city.countryCode) == nil {
      report.error(city.id, "country \(city.countryCode) is not in the catalogue")
    }
    for country in catalogue.countries {
      if country.boundary.isEmpty { report.error(country.code, "no outline in boundaries.json") }
      if country.illustrationFile == nil { report.warning(country.code, "no handmade illustration yet") }
      if country.arrivalStampFile == nil || country.departureStampFile == nil {
        report.warning(country.code, "no handmade stamps yet")
      }
    }
  }

  private func check(_ item: Collectible, in catalogue: Catalogue, _ report: inout Report) {
    if item.name.trimmingCharacters(in: .whitespaces).isEmpty { report.error(item.id, "missing name") }
    if item.summary.trimmingCharacters(in: .whitespaces).isEmpty { report.error(item.id, "missing description") }
    if item.model.usdzFile == nil { report.warning(item.id, "no handmade model yet; showing placeholder") }
    if !radiusRange.contains(item.radiusMeters) {
      report.error(item.id, "radius \(Int(item.radiusMeters)) m is outside \(radiusRange)")
    }
    guard let city = catalogue.city(id: item.cityID) else {
      report.error(item.id, "unknown city \(item.cityID)")
      return
    }
    if item.center.distance(to: city.center) > city.radiusMeters {
      report.error(item.id, "point is outside its city \(city.name)")
    }
  }

  private func checkOverlaps(_ items: [Collectible], _ report: inout Report) {
    for i in items.indices {
      for j in items.indices where j > i {
        let a = items[i]
        let b = items[j]
        if a.center.distance(to: b.center) < a.radiusMeters + b.radiusMeters {
          report.error(a.id, "radius overlaps \(b.id)")
        }
      }
    }
  }

  private func duplicates(_ values: [String]) -> [String] {
    var seen: Set<String> = []
    var dupes: [String] = []
    for value in values where !seen.insert(value).inserted {
      dupes.append(value)
    }
    return dupes
  }
}
