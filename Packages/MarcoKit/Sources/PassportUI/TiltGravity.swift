import Foundation

/// Turns device motion into page gravity, relative to however the phone is being held.
///
/// People hold a phone upright or at an angle, not flat on a table, so raw gravity would pile
/// everything at the bottom of the screen. Instead the page treats the current holding angle as
/// "level": items stay pressed onto the page, and only *changes* in tilt (plus shakes) push them
/// around. The neutral angle slowly follows the phone, so a new holding position settles after a
/// moment.
public struct TiltGravity: Sendable {
  /// Seconds for the neutral angle to catch up with a new holding position.
  public var settleTime: Double = 2.5
  /// How strongly a change in tilt pushes items, as a multiple of real gravity.
  public var tiltGain: Double = 2
  /// How strongly a shake throws items sideways.
  public var shakeGain: Double = 1.5
  /// How strongly moving the phone up and down tosses items into the air, like jerking a tray.
  public var tossGain: Double = 2.5
  /// How much of each new acceleration reading reaches the items (0 to 1). Higher feels snappier.
  public var shakeResponse: Double = 0.7
  /// Tilt changes smaller than this (in g) are ignored, so hand tremor doesn't jiggle resting items.
  public var tiltDeadzone: Double = 0.02
  /// Accelerations smaller than this (in g) are not shakes, just a hand moving.
  public var shakeDeadzone: Double = 0.12
  /// The strongest sideways push, as a multiple of gravity. Keeps a jolt from firing items through walls.
  public var maxPush: Double = 3
  /// The strongest upward toss, as a multiple of gravity.
  public var maxToss: Double = 3

  static let g: Float = 9.81

  private var neutral: SIMD3<Double>?
  private var smoothedShake = SIMD3<Double>.zero

  public init() {}

  /// Forgets the holding angle, so the next reading becomes level.
  public mutating func reset() {
    neutral = nil
    smoothedShake = .zero
  }

  /// - Parameters:
  ///   - gravity: device gravity in g, device axes (Core Motion's `CMDeviceMotion.gravity`).
  ///   - userAcceleration: device acceleration without gravity, in g.
  ///   - deltaTime: seconds since the previous update.
  /// - Returns: scene gravity in m/s². The page lies in the x/z plane, the camera looks down -y,
  ///   and the top of the screen is -z.
  public mutating func update(
    gravity: SIMD3<Double>,
    userAcceleration: SIMD3<Double> = .zero,
    deltaTime: Double
  ) -> SIMD3<Float> {
    let reference = neutral ?? gravity
    let blend = min(max(deltaTime / settleTime, 0), 1)
    neutral = reference + (gravity - reference) * blend

    let tilt = Self.softDeadzone(gravity - reference, tiltDeadzone) * tiltGain
    // Moving the phone one way throws items the other way, like a real tray: speed it up and they
    // lag behind, stop it and they carry on. Lightly smoothed, so sensor noise doesn't reach them.
    smoothedShake += (userAcceleration - smoothedShake) * shakeResponse
    let shake = -Self.softDeadzone(smoothedShake, shakeDeadzone)
    var push = tilt + shake * shakeGain
    let sideways = (push.x * push.x + push.y * push.y).squareRoot()
    if sideways > maxPush { push *= maxPush / sideways }
    // Real up and down, whichever way the phone is held: jerking it up presses items into the
    // page; stopping at the top, or jerking it down, lifts them off it. (Measured along gravity,
    // not through the screen: held at an angle, most up-and-down motion runs along the screen.)
    let toss = min(
      max(Self.lift(smoothedShake, gravity: gravity, deadzone: shakeDeadzone) * tossGain, -maxToss), maxToss)
    // Device +x is screen right (scene +x); device +y is screen top (scene -z).
    return SIMD3(Float(push.x) * Self.g, Float(toss - 1) * Self.g, Float(-push.y) * Self.g)
  }

  /// How much an acceleration throws items upwards off the page, in g: the opposite of the
  /// phone's own upward acceleration, less a deadzone.
  static func lift(_ acceleration: SIMD3<Double>, gravity: SIMD3<Double>, deadzone: Double) -> Double {
    let length = (gravity * gravity).sum().squareRoot()
    guard length > 0.1 else { return 0 }
    let upward = -(acceleration * gravity).sum() / length
    guard abs(upward) > deadzone else { return 0 }
    return -(upward - deadzone * (upward > 0 ? 1 : -1))
  }

  /// Shrinks a vector's length by `threshold`, down to zero, keeping its direction.
  static func softDeadzone(_ vector: SIMD3<Double>, _ threshold: Double) -> SIMD3<Double> {
    let length = (vector * vector).sum().squareRoot()
    guard length > threshold else { return .zero }
    return vector * ((length - threshold) / length)
  }
}
