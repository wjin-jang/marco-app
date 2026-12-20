import Foundation

/// The side of the screen items come in from: the side the new page turned in from.
public enum EntrySide: String, Sendable, Hashable, CaseIterable, Codable {
  case left
  case right

  /// +1 for the right edge, -1 for the left, along the page's x axis.
  var sign: Float { self == .right ? 1 : -1 }
}

/// When and where each item enters the page.
///
/// Every item starts fully past the screen edge on its own lane down the page, so items arriving
/// together never stack. It is then slid onto the page along a fixed path that the walls cannot
/// stop, and let go once it is fully on the page (see ``PageStage``).
struct ArrivalSlot: Sendable, Equatable {
  var index: Int
  /// Seconds after the arrival begins at which this item starts sliding in.
  var startTime: Double
  /// Distance down the page from its centre (scene z), in metres.
  var lane: Float
  /// Speed and direction of the slide, and the speed it keeps when let go.
  var velocity: SIMD3<Float>
  /// Spin while sliding (about the vertical axis only, so it cannot dip into the page).
  var slideSpin: SIMD3<Float>
  /// Spin it is given when let go, so it tumbles as it lands.
  var releaseSpin: SIMD3<Float>
}

enum ArrivalPlan {
  /// The largest distance from an item's centre to its edge, for any placeholder in any
  /// orientation. Lanes are spaced by this so items arriving side by side do not touch.
  static let maxReach: Float = 0.05

  /// Plans the arrival of `count` items from `side` onto a page of `page` metres.
  static func slots(count: Int, page: SIMD2<Float>, side: EntrySide, physics: PagePhysics) -> [ArrivalSlot] {
    let usable = max(page.y - 2 * maxReach, 0)
    let laneCount = max(1, Int(usable / (2 * maxReach)) + 1)
    let spacing = laneCount > 1 ? usable / Float(laneCount - 1) : 0
    return (0..<count).map { index in
      let i = Float(index)
      // Visit the lanes in an uneven but repeatable order, so neighbours in time are far apart.
      let laneIndex = min(Int((i * 0.618_034).truncatingRemainder(dividingBy: 1) * Float(laneCount)), laneCount - 1)
      let lane = -usable / 2 + Float(laneIndex) * spacing
      // Some thrown harder than others, so they come to rest at different distances from the edge.
      let speed = physics.entrySpeed * (0.8 + 0.5 * (i * 0.37 + 0.2).truncatingRemainder(dividingBy: 1))
      return ArrivalSlot(
        index: index,
        startTime: Double(index) * physics.entryInterval,
        lane: lane,
        velocity: [-side.sign * speed, 0, 0],
        slideSpin: [0, sin(i * 1.3) * 4, 0],
        releaseSpin: [sin(i * 2.3) * 6, cos(i * 1.1) * 3, -side.sign * 7]
      )
    }
  }

  /// Where an item with the given reach starts: just past the screen edge, high enough that it
  /// clears the page in any orientation.
  static func start(for slot: ArrivalSlot, reach: Float, page: SIMD2<Float>, side: EntrySide) -> SIMD3<Float> {
    [side.sign * (page.x / 2 + reach + 0.005), reach + 0.002, slot.lane]
  }
}
