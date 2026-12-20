import Foundation

#if os(iOS)
  import CoreMotion
#endif

/// The one reader of the phone's motion sensors for the whole app.
///
/// Every page reads tilt from here, so there is only ever one motion manager, however many views
/// exist. It turns raw sensor data into a sideways push with ``TiltGravity`` (the holding angle
/// counts as level), smooths it, and lets a test inject tilt in place of the sensors.
@MainActor
public final class MotionSource {
  public static let shared = MotionSource()

  /// Tilt injected by the self-test or the simulator, in m/s² along the page (x right, z down the
  /// screen). While set, the sensors are ignored.
  public var injectedPush: SIMD3<Float>?

  /// The push to apply to items, in m/s²: x and z along the page, y up towards the camera.
  /// Zero when the phone is still.
  public var push: SIMD3<Float> { injectedPush ?? smoothedPush }

  private var smoothedPush = SIMD3<Float>.zero
  private var tilt = TiltGravity()
  private var lastTimestamp: TimeInterval?
  private var users = 0

  #if os(iOS)
    private let manager = CMMotionManager()
  #endif

  /// How much of each new reading reaches the output (0 to 1). Lower is smoother.
  static let smoothing: Float = 0.6

  public init() {}

  /// Starts the sensors for one more user. Pair every call with ``stop()``.
  public func start() {
    users += 1
    guard users == 1 else { return }
    #if os(iOS)
      guard manager.isDeviceMotionAvailable else { return }
      tilt.reset()
      lastTimestamp = nil
      smoothedPush = .zero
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

  /// Releases one user's hold on the sensors; they stop when nobody needs them.
  public func stop() {
    users = max(users - 1, 0)
    guard users == 0 else { return }
    #if os(iOS)
      manager.stopDeviceMotionUpdates()
    #endif
    smoothedPush = .zero
  }

  /// Applies tilt settings from the physics playground.
  public func configure(_ physics: PagePhysics) {
    tilt.tiltGain = physics.tiltGain
    tilt.shakeGain = physics.shakeGain
    tilt.tossGain = physics.tossGain
    tilt.settleTime = physics.settleTime
  }

  private func update(gravity: SIMD3<Double>, acceleration: SIMD3<Double>, timestamp: TimeInterval) {
    let deltaTime = lastTimestamp.map { timestamp - $0 } ?? 0
    lastTimestamp = timestamp
    let scene = tilt.update(gravity: gravity, userAcceleration: acceleration, deltaTime: deltaTime)
    // Everything except steady gravity, which the scene already has: sideways tilt and shake,
    // and the up-and-down toss.
    let target = SIMD3<Float>(scene.x, scene.y + TiltGravity.g, scene.z)
    // Snap to exactly zero once still, so resting items get no force at all and can sleep.
    smoothedPush = target == .zero ? .zero : smoothedPush + (target - smoothedPush) * Self.smoothing
  }
}
