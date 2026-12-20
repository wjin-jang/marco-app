import Foundation

/// The feel of a page: how items fall, slide, bounce and arrive.
/// The physics playground in the dev tools edits these live; ``standard`` is what ships.
public struct PagePhysics: Hashable, Sendable {
  /// Multiplies gravity from the motion sensors.
  public var gravityScale: Float = 1
  public var staticFriction: Float = 0.6
  public var dynamicFriction: Float = 0.5
  /// Bounciness: 0 is a dead stop, 1 keeps all its speed.
  public var restitution: Float = 0.3
  /// How quickly sliding slows down on its own, beyond friction.
  public var linearDamping: Float = 0.1
  /// How quickly spinning slows down on its own.
  public var angularDamping: Float = 0.1
  /// How strongly a change in tilt pushes items, as a multiple of real gravity.
  public var tiltGain: Double = 2
  /// How strongly a shake throws items sideways.
  public var shakeGain: Double = 1.5
  /// How strongly moving the phone up and down tosses items into the air.
  public var tossGain: Double = 1.5
  /// Seconds for a new holding angle to become "level".
  public var settleTime: Double = 2.5
  /// Speed in metres per second at which items slide in from the side of the page.
  public var entrySpeed: Float = 0.9
  /// Seconds between one item and the next sliding in.
  public var entryInterval: Double = 0.05
  /// Seconds between the page turn landing and the first item sliding in.
  public var entryDelay: Double = 0.3

  public init() {}

  public static let standard = PagePhysics()
}
