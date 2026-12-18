import Foundation
import Observation

#if os(iOS)
  import CoreMotion
#endif

/// Device gravity from Core Motion, mapped into the page scene.
///
/// The page lies in the scene's x/z plane with the camera looking down -y and the top of the
/// screen towards -z. A phone lying flat gives straight-down gravity; tilting slides items.
@MainActor
@Observable
final class MotionGravity {
  nonisolated static let standardGravity: Float = 9.81

  private(set) var sceneGravity: SIMD3<Float> = [0, -standardGravity, 0]

  #if os(iOS)
    @ObservationIgnored private let manager = CMMotionManager()
  #endif

  func start() {
    #if os(iOS)
      guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
      manager.deviceMotionUpdateInterval = 1 / 30
      manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
        guard let gravity = motion?.gravity else { return }
        MainActor.assumeIsolated {
          self?.update(x: gravity.x, y: gravity.y, z: gravity.z)
        }
      }
    #endif
  }

  func stop() {
    #if os(iOS)
      manager.stopDeviceMotionUpdates()
    #endif
  }

  /// Maps device gravity (in g, device axes) to scene gravity (m/s²).
  func update(x: Double, y: Double, z: Double) {
    sceneGravity = Self.sceneGravity(deviceX: x, deviceY: y, deviceZ: z)
  }

  nonisolated static func sceneGravity(deviceX: Double, deviceY: Double, deviceZ: Double) -> SIMD3<Float> {
    SIMD3(Float(deviceX), Float(deviceZ), Float(-deviceY)) * standardGravity
  }
}
