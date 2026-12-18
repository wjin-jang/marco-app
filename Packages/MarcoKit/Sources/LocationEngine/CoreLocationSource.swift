import Catalogue
import CoreLocation
import Foundation

/// Real fixes from Core Location.
///
/// Scaffold version: live updates while the app runs, under a `CLServiceSession`.
/// The rolling `CLMonitor` geofences, significant-change and visit monitoring from the
/// design doc arrive with the background-detection milestone, feeding the same engine.
public struct CoreLocationSource: LocationSource {
  public init() {}

  public func fixes() -> AsyncStream<LocationFix> {
    AsyncStream { continuation in
      let task = Task {
        #if os(iOS)
          // Makes the need for background authorisation explicit to the system.
          let session = CLServiceSession(authorization: .always)
          defer { session.invalidate() }
        #endif
        do {
          for try await update in CLLocationUpdate.liveUpdates() {
            guard let location = update.location else { continue }
            continuation.yield(
              LocationFix(
                coordinate: Coordinate(
                  latitude: location.coordinate.latitude,
                  longitude: location.coordinate.longitude
                ),
                horizontalAccuracy: location.horizontalAccuracy,
                timestamp: location.timestamp
              )
            )
          }
        } catch {
          // Updates end when the task is cancelled or authorisation is revoked.
        }
        continuation.finish()
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }
}
