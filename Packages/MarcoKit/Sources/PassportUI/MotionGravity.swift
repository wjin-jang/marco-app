import Foundation
import Observation

#if os(iOS)
  import CoreMotion
#endif

/// Feeds Core Motion into ``TiltGravity`` and publishes the result for the page scene.
@MainActor
@Observable
final class MotionGravity {
  /// Read every frame by the page scene, not by SwiftUI, so it doesn't redraw views 60 times a second.
  @ObservationIgnored private(set) var sceneGravity: SIMD3<Float> = [0, -TiltGravity.g, 0]

  @ObservationIgnored private var tilt = TiltGravity()
  @ObservationIgnored private var lastTimestamp: TimeInterval?

  #if os(iOS)
    @ObservationIgnored private let manager = CMMotionManager()
  #endif

  func start() {
    #if os(iOS)
      guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
      var fresh = TiltGravity()
      fresh.tiltGain = tilt.tiltGain
      fresh.shakeGain = tilt.shakeGain
      fresh.settleTime = tilt.settleTime
      tilt = fresh
      lastTimestamp = nil
      manager.deviceMotionUpdateInterval = 1 / 60
      manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
        guard let motion else { return }
        let gravity = SIMD3(motion.gravity.x, motion.gravity.y, motion.gravity.z)
        let acceleration = SIMD3(motion.userAcceleration.x, motion.userAcceleration.y, motion.userAcceleration.z)
        let timestamp = motion.timestamp
        MainActor.assumeIsolated {
          self?.update(gravity: gravity, acceleration: acceleration, timestamp: timestamp)
        }
      }
    #endif
  }

  /// Applies tilt settings from the physics playground. Takes effect on the next motion update.
  func configure(_ physics: PagePhysics) {
    tilt.tiltGain = physics.tiltGain
    tilt.shakeGain = physics.shakeGain
    tilt.settleTime = physics.settleTime
  }

  func stop() {
    #if os(iOS)
      manager.stopDeviceMotionUpdates()
    #endif
  }

  private func update(gravity: SIMD3<Double>, acceleration: SIMD3<Double>, timestamp: TimeInterval) {
    let deltaTime = lastTimestamp.map { timestamp - $0 } ?? 0
    lastTimestamp = timestamp
    sceneGravity = tilt.update(gravity: gravity, userAcceleration: acceleration, deltaTime: deltaTime)
  }
}
