import Testing

@testable import PassportUI

@Suite("Tilt gravity")
struct TiltGravityTests {
  let upright = SIMD3<Double>(0, -1, 0)  // phone held vertically in portrait
  let flat = SIMD3<Double>(0, 0, -1)  // phone lying face up

  @Test("Holding the phone still at any angle keeps items pressed flat, with no sideways pull")
  func stillAtAnyAngle() {
    for holding in [upright, flat, SIMD3(0, -0.7, -0.7), SIMD3(0.3, -0.6, -0.74)] {
      var tilt = TiltGravity()
      var gravity = SIMD3<Float>.zero
      for _ in 0..<10 { gravity = tilt.update(gravity: holding, deltaTime: 1 / 60) }
      #expect(abs(gravity.x) < 0.001 && abs(gravity.z) < 0.001, "\(holding)")
      #expect(gravity.y < 0)
    }
  }

  @Test("Tipping the right edge down sends items right; tipping the top back sends them down the screen")
  func tiltDirections() {
    var right = TiltGravity()
    _ = right.update(gravity: upright, deltaTime: 0)
    #expect(right.update(gravity: SIMD3(0.3, -0.95, 0), deltaTime: 1 / 60).x > 0)

    var back = TiltGravity()
    _ = back.update(gravity: SIMD3(0, -0.7, -0.7), deltaTime: 0)
    // Tilting further upright puts more gravity along -y: items slide to the bottom (+z).
    #expect(back.update(gravity: upright, deltaTime: 1 / 60).z > 0)
  }

  @Test("A new holding angle settles back to neutral")
  func settles() {
    var tilt = TiltGravity()
    _ = tilt.update(gravity: upright, deltaTime: 0)
    var gravity = SIMD3<Float>.zero
    for _ in 0..<(60 * 15) { gravity = tilt.update(gravity: SIMD3(0.4, -0.9, 0), deltaTime: 1 / 60) }
    #expect(abs(gravity.x) < 0.05)
  }

  @Test("Moving the phone up presses items down; stopping at the top lifts them off the page")
  func toss() {
    var lift = TiltGravity()
    _ = lift.update(gravity: flat, deltaTime: 0)
    // Face up, device +z is up. Slowing down at the top of a lift is a downward acceleration.
    let stopping = lift.update(gravity: flat, userAcceleration: SIMD3(0, 0, -1), deltaTime: 1 / 60)
    #expect(stopping.y > -TiltGravity.g * 0.5, "items get lighter and can leave the page")

    var press = TiltGravity()
    _ = press.update(gravity: flat, deltaTime: 0)
    let rising = press.update(gravity: flat, userAcceleration: SIMD3(0, 0, 1), deltaTime: 1 / 60)
    #expect(rising.y < -TiltGravity.g * 1.5, "items are pressed into the page")
  }

  @Test("Up and down tosses items however the phone is held, not only when it lies flat")
  func tossAtAnAngle() {
    for holding in [upright, flat, SIMD3(0, -0.7, -0.7)] {
      var tilt = TiltGravity()
      _ = tilt.update(gravity: holding, deltaTime: 0)
      // Stopping at the top of a lift: the phone accelerates downwards, along gravity.
      let stopping = tilt.update(gravity: holding, userAcceleration: holding, deltaTime: 1 / 60)
      #expect(stopping.y > -TiltGravity.g * 0.5, "\(holding)")
    }
  }

  @Test("A hard sideways jolt is capped, and so is a toss")
  func capped() {
    var tilt = TiltGravity()
    _ = tilt.update(gravity: flat, deltaTime: 0)
    var gravity = SIMD3<Float>.zero
    for _ in 0..<10 { gravity = tilt.update(gravity: flat, userAcceleration: SIMD3(-20, 0, -20), deltaTime: 1 / 60) }
    #expect(gravity.x <= Float(tilt.maxPush) * TiltGravity.g + 0.01)
    #expect(gravity.y <= Float(tilt.maxToss - 1) * TiltGravity.g + 0.01)
  }
}
