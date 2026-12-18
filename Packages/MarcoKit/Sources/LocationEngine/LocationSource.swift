import Catalogue
import Foundation

/// One position reading. Real ones come from Core Location; fake ones from the simulator.
public struct LocationFix: Hashable, Sendable {
  public var coordinate: Coordinate
  /// Horizontal accuracy in metres; smaller is better.
  public var horizontalAccuracy: Double
  public var timestamp: Date

  public init(coordinate: Coordinate, horizontalAccuracy: Double = 10, timestamp: Date) {
    self.coordinate = coordinate
    self.horizontalAccuracy = horizontalAccuracy
    self.timestamp = timestamp
  }
}

/// Where fixes come from. The engine never talks to Core Location directly,
/// so tests and the location simulator exercise exactly the same code as a real trip.
public protocol LocationSource: Sendable {
  func fixes() -> AsyncStream<LocationFix>
}

/// Plays back a fixed list of fixes, optionally paced in real time.
public struct ReplayLocationSource: LocationSource {
  public var fixList: [LocationFix]
  /// How many simulated seconds pass per real second. `nil` plays instantly.
  public var speed: Double?

  public init(fixes: [LocationFix], speed: Double? = nil) {
    self.fixList = fixes
    self.speed = speed
  }

  public func fixes() -> AsyncStream<LocationFix> {
    let fixList = fixList
    let speed = speed
    return AsyncStream { continuation in
      let task = Task {
        var previous: Date?
        for fix in fixList {
          if let speed, speed > 0, let previous {
            let gap = fix.timestamp.timeIntervalSince(previous) / speed
            if gap > 0 { try? await Task.sleep(for: .seconds(gap)) }
          }
          if Task.isCancelled { break }
          continuation.yield(fix)
          previous = fix.timestamp
        }
        continuation.finish()
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }
}
