#if DEBUG
  import Catalogue
  import Foundation
  import LocationEngine
  import Observation

  /// Drives the ``LocationEngine`` with fake fixes in place of Core Location.
  @MainActor
  @Observable
  public final class LocationSimulator {
    public let engine: LocationEngine
    /// Simulated seconds per real second while playing a trip.
    public var speed: Double = 60
    public private(set) var nowPlaying: String?

    public init(engine: LocationEngine) {
      self.engine = engine
    }

    public func play(_ trip: SimulatedTrip) {
      play(trip.fixes(startingAt: Date()), named: trip.name)
    }

    public func play(_ fixes: [LocationFix], named name: String) {
      nowPlaying = name
      engine.start(ReplayLocationSource(fixes: fixes, speed: speed))
    }

    /// Jumps straight to a collectible and stays long enough to collect it, instantly.
    public func teleport(to collectible: Collectible) {
      let trip = SimulatedTrip.teleport(to: collectible, rules: engine.tracker.rules)
      engine.stop()
      nowPlaying = nil
      for fix in trip.fixes(startingAt: Date()) { engine.ingest(fix) }
    }

    public func playGPX(_ data: Data, named name: String) throws {
      play(try GPXParser.fixes(from: data, start: Date()), named: name)
    }

    public func stop() {
      engine.stop()
      nowPlaying = nil
    }
  }
#endif
