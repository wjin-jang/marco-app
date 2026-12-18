import Catalogue
import Foundation
import Observation

/// One line in the visit log: every engine event, with a human-readable explanation.
public struct EngineLogEntry: Identifiable, Hashable, Sendable {
  public let id = UUID()
  public let event: EngineEvent
  public let message: String
}

/// Runs a ``VisitTracker`` against a ``LocationSource`` and publishes what happens.
@MainActor
@Observable
public final class LocationEngine {
  public private(set) var tracker: VisitTracker
  public private(set) var lastFix: LocationFix?
  public private(set) var log: [EngineLogEntry] = []
  public private(set) var isRunning = false
  /// Called for every event, after it is logged.
  public var onEvent: (@MainActor (EngineEvent) -> Void)?
  /// Called for every fix the engine accepts. `isLive` is true only for real Core Location fixes,
  /// so the trip recorder never records the simulator.
  public var onFix: (@MainActor (_ fix: LocationFix, _ isLive: Bool) -> Void)?
  /// True while real Core Location is driving the engine.
  public private(set) var isUsingRealLocation = false

  private var task: Task<Void, Never>?

  public init(catalogue: Catalogue, rules: VisitRules = VisitRules()) {
    self.tracker = VisitTracker(catalogue: catalogue, rules: rules)
  }

  public var currentCountry: String? { tracker.currentCountry }

  /// Switches to a new source, stopping the previous one.
  public func start(_ source: any LocationSource) {
    stop()
    isRunning = true
    let isLive = source is CoreLocationSource
    isUsingRealLocation = isLive
    task = Task { [weak self] in
      for await fix in source.fixes() {
        guard let self, !Task.isCancelled else { break }
        self.ingest(fix, isLive: isLive)
      }
      self?.isRunning = false
    }
  }

  public func stop() {
    task?.cancel()
    task = nil
    isRunning = false
    isUsingRealLocation = false
  }

  /// Feeds one fix straight in, e.g. a simulator teleport.
  public func ingest(_ fix: LocationFix, isLive: Bool = false) {
    lastFix = fix
    onFix?(fix, isLive)
    for event in tracker.handle(fix) {
      log.append(EngineLogEntry(event: event, message: describe(event)))
      onEvent?(event)
    }
  }

  public func clearLog() {
    log.removeAll()
  }

  private func describe(_ event: EngineEvent) -> String {
    let catalogue = tracker.catalogue
    func name(_ id: String) -> String { catalogue.collectible(id: id)?.name ?? id }
    func country(_ code: String) -> String { catalogue.country(code: code)?.name ?? code }
    switch event {
    case .enteredCountry(let code, _): return "Arrived in \(country(code))"
    case .leftCountry(let code, _): return "Departed \(country(code))"
    case .geofencesRefreshed(let ids, _): return "Watching \(ids.count) nearest collectibles"
    case .regionEntered(let id, _): return "Entered \(name(id)); waiting to confirm"
    case .visitConfirmed(let id, _): return "Collected \(name(id))"
    case .visitRejected(let id, let reason, _): return "Didn't count \(name(id)): \(reason)"
    }
  }
}
