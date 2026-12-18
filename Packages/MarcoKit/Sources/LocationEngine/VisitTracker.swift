import Catalogue
import Foundation

/// Something the engine noticed. These feed the collection layer and the visit log.
public enum EngineEvent: Hashable, Sendable {
  case enteredCountry(code: String, at: Date)
  case leftCountry(code: String, at: Date)
  case geofencesRefreshed(collectibleIDs: [String], at: Date)
  case regionEntered(collectibleID: String, at: Date)
  case visitConfirmed(collectibleID: String, at: Date)
  case visitRejected(collectibleID: String, reason: String, at: Date)

  public var date: Date {
    switch self {
    case .enteredCountry(_, let at), .leftCountry(_, let at), .geofencesRefreshed(_, let at),
      .regionEntered(_, let at), .visitConfirmed(_, let at), .visitRejected(_, _, let at):
      at
    }
  }
}

public struct VisitRules: Hashable, Sendable {
  /// iOS watches at most 20 regions: 19 collectibles plus one refresh region.
  public var geofenceSlots = 19
  /// A fix must be at least this accurate to count towards a visit.
  public var maxAccuracyMeters = 50.0
  /// Fixes worse than this are ignored entirely (no border changes from a bad fix).
  public var discardAccuracyMeters = 1_000.0
  /// How long the user must stay inside before a visit counts, unless the collectible overrides it.
  public var dwellSeconds = 120.0
  /// Smallest refresh region radius.
  public var minimumRefreshRadiusMeters = 1_000.0
  /// How long the user must be outside every known country before Marco counts it as leaving.
  /// Coastlines are only accurate to a few hundred metres, so a walk along a pier or beach can step
  /// "outside" the country for a while. Arriving in another known country counts at once, and the
  /// departure is always dated to the first fix outside.
  public var departureGraceSeconds = 30.0 * 60

  public init() {}
}

/// The pure decision logic behind location detection: border crossings, the rolling
/// set of geofences, and visit confirmation. Deterministic and clock-free (it uses fix timestamps),
/// so tests and simulated trips can run thousands of fixes instantly.
public struct VisitTracker: Sendable {
  public let catalogue: Catalogue
  public var rules: VisitRules

  public private(set) var currentCountry: String?
  /// When the user first stepped outside every known country, while that is still unconfirmed.
  public private(set) var outsideSince: Date?
  public private(set) var monitoredIDs: [String] = []
  public private(set) var refreshCenter: Coordinate?
  public private(set) var refreshRadius: Double = 0

  private let grid: SpatialGrid
  private let locator: CountryLocator
  /// Collectibles the user is inside right now, with the time they entered.
  private var inside: [String: Date] = [:]
  private var confirmed: Set<String> = []

  public init(catalogue: Catalogue, rules: VisitRules = VisitRules()) {
    self.catalogue = catalogue
    self.rules = rules
    self.grid = SpatialGrid(collectibles: catalogue.collectibles)
    self.locator = CountryLocator(countries: catalogue.countries)
  }

  public mutating func handle(_ fix: LocationFix) -> [EngineEvent] {
    guard fix.horizontalAccuracy >= 0, fix.horizontalAccuracy <= rules.discardAccuracyMeters else { return [] }
    var events: [EngineEvent] = []
    events += updateCountry(fix)
    events += refreshGeofencesIfNeeded(fix)
    events += updateVisits(fix)
    return events
  }

  private mutating func updateCountry(_ fix: LocationFix) -> [EngineEvent] {
    let code = locator.country(at: fix.coordinate)?.code
    guard code != currentCountry else {
      outsideSince = nil
      return []
    }
    guard let currentCountry else {
      // Arriving from nowhere, such as on first launch or after a confirmed departure.
      self.currentCountry = code
      return code.map { [.enteredCountry(code: $0, at: fix.timestamp)] } ?? []
    }
    guard let code else {
      // Outside every known country: wait out the grace period before counting a departure.
      let since = outsideSince ?? fix.timestamp
      outsideSince = since
      guard fix.timestamp.timeIntervalSince(since) >= rules.departureGraceSeconds else { return [] }
      self.currentCountry = nil
      outsideSince = nil
      return [.leftCountry(code: currentCountry, at: since)]
    }
    // Straight into another known country, for example through the Channel Tunnel.
    let departed = outsideSince ?? fix.timestamp
    self.currentCountry = code
    outsideSince = nil
    return [.leftCountry(code: currentCountry, at: departed), .enteredCountry(code: code, at: fix.timestamp)]
  }

  private mutating func refreshGeofencesIfNeeded(_ fix: LocationFix) -> [EngineEvent] {
    if let refreshCenter, fix.coordinate.distance(to: refreshCenter) <= refreshRadius {
      return []
    }
    let nearest = grid.nearest(rules.geofenceSlots, to: fix.coordinate)
    let previous = monitoredIDs
    monitoredIDs = nearest.map(\.id)
    refreshCenter = fix.coordinate
    // Reload once the user has covered half the distance to the farthest watched collectible.
    let farthest = nearest.last.map { $0.center.distance(to: fix.coordinate) } ?? 0
    refreshRadius = max(farthest / 2, rules.minimumRefreshRadiusMeters)
    // Forget pending visits for collectibles no longer watched.
    inside = inside.filter { monitoredIDs.contains($0.key) }
    // Only report when the watched set actually changes, to keep the visit log readable.
    guard Set(previous) != Set(monitoredIDs) else { return [] }
    return [.geofencesRefreshed(collectibleIDs: monitoredIDs, at: fix.timestamp)]
  }

  private mutating func updateVisits(_ fix: LocationFix) -> [EngineEvent] {
    var events: [EngineEvent] = []
    for id in monitoredIDs {
      guard let item = catalogue.collectible(id: id) else { continue }
      let isInside = fix.coordinate.distance(to: item.center) <= item.radiusMeters
      if isInside {
        if inside[id] == nil {
          inside[id] = fix.timestamp
          events.append(.regionEntered(collectibleID: id, at: fix.timestamp))
        }
        if let entered = inside[id], !confirmed.contains(id), fix.horizontalAccuracy <= rules.maxAccuracyMeters {
          let dwell = item.dwellSeconds ?? rules.dwellSeconds
          if fix.timestamp.timeIntervalSince(entered) >= dwell {
            confirmed.insert(id)
            events.append(.visitConfirmed(collectibleID: id, at: fix.timestamp))
          }
        }
      } else if inside[id] != nil {
        inside[id] = nil
        if confirmed.remove(id) == nil {
          events.append(.visitRejected(collectibleID: id, reason: "left before the dwell time", at: fix.timestamp))
        }
      }
    }
    return events
  }
}
