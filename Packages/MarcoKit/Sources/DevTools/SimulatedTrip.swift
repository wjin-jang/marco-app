#if DEBUG
  import Catalogue
  import Foundation
  import LocationEngine

  /// A scripted journey for the location simulator, such as
  /// "land at Heathrow, train to Paris, walk to the Louvre".
  public struct SimulatedTrip: Hashable, Sendable, Identifiable {
    public enum Mode: String, Hashable, Sendable {
      case walk, tube, train, car, plane

      /// Typical speed in metres per second.
      public var speed: Double {
        switch self {
        case .walk: 1.4
        case .tube: 12
        case .train: 50
        case .car: 13
        case .plane: 230
        }
      }
    }

    public struct Stop: Hashable, Sendable {
      public var name: String
      public var coordinate: Coordinate
      /// How long to stay before moving on.
      public var dwellSeconds: Double
      /// How the traveller gets here from the previous stop.
      public var mode: Mode

      public init(_ name: String, _ latitude: Double, _ longitude: Double, dwell: Double = 0, by mode: Mode = .walk) {
        self.name = name
        self.coordinate = Coordinate(latitude: latitude, longitude: longitude)
        self.dwellSeconds = dwell
        self.mode = mode
      }
    }

    public var name: String
    public var stops: [Stop]
    public var id: String { name }

    public init(name: String, stops: [Stop]) {
      self.name = name
      self.stops = stops
    }

    /// Turns the script into timestamped fixes, one every `interval` simulated seconds.
    public func fixes(
      startingAt start: Date = Date(timeIntervalSince1970: 1_800_000_000),
      interval: TimeInterval = 20,
      accuracy: Double = 10
    ) -> [LocationFix] {
      guard let first = stops.first else { return [] }
      var fixes: [LocationFix] = []
      var clock = start
      func emit(_ coordinate: Coordinate) {
        fixes.append(LocationFix(coordinate: coordinate, horizontalAccuracy: accuracy, timestamp: clock))
      }
      func stay(at coordinate: Coordinate, for seconds: Double) {
        emit(coordinate)
        var elapsed = 0.0
        while elapsed < seconds {
          let step = min(interval, seconds - elapsed)
          clock += step
          elapsed += step
          emit(coordinate)
        }
      }

      stay(at: first.coordinate, for: first.dwellSeconds)
      for (from, to) in zip(stops, stops.dropFirst()) {
        let distance = from.coordinate.distance(to: to.coordinate)
        let duration = distance / to.mode.speed
        let steps = max(Int((duration / interval).rounded(.up)), 1)
        for step in 1...steps {
          clock += duration / Double(steps)
          emit(from.coordinate.interpolated(to: to.coordinate, fraction: Double(step) / Double(steps)))
        }
        if to.dwellSeconds > 0 {
          stay(at: to.coordinate, for: to.dwellSeconds)
        }
      }
      return fixes
    }

    /// Standing still at a collectible long enough for the visit to count.
    public static func teleport(to collectible: Collectible, rules: VisitRules = VisitRules()) -> SimulatedTrip {
      let dwell = (collectible.dwellSeconds ?? rules.dwellSeconds) + 30
      return SimulatedTrip(
        name: "Teleport to \(collectible.name)",
        stops: [
          Stop(collectible.name, collectible.center.latitude, collectible.center.longitude, dwell: dwell)
        ]
      )
    }
  }

  extension SimulatedTrip {
    /// Built-in scripts. Add more here as cities launch.
    public static let builtIn: [SimulatedTrip] = [londonToParis, londonLandmarksWalk]

    public static let londonToParis = SimulatedTrip(
      name: "Heathrow → Big Ben → Eurostar → Louvre",
      stops: [
        Stop("Heathrow Terminal 5", 51.4700, -0.4543, dwell: 600),
        Stop("Westminster", 51.5010, -0.1250, dwell: 180, by: .tube),
        Stop("Big Ben", 51.5007, -0.1246, dwell: 180),
        Stop("St Pancras", 51.5310, -0.1260, dwell: 900, by: .tube),
        Stop("Folkestone tunnel portal", 51.0950, 1.1300, by: .train),
        Stop("Calais tunnel portal", 50.9300, 1.8000, by: .train),
        Stop("Gare du Nord", 48.8809, 2.3553, dwell: 300, by: .train),
        Stop("Louvre", 48.8606, 2.3376, dwell: 600),
      ]
    )

    public static let londonLandmarksWalk = SimulatedTrip(
      name: "London landmarks walk",
      stops: [
        Stop("Buckingham Palace", 51.5014, -0.1419, dwell: 180),
        Stop("Big Ben", 51.5007, -0.1246, dwell: 180),
        Stop("St Paul's", 51.5138, -0.0984, dwell: 180),
        Stop("Tower of London", 51.5081, -0.0759, dwell: 180),
        Stop("Tower Bridge", 51.5055, -0.0754, dwell: 60),
      ]
    )
  }
#endif
