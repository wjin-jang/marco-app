import Catalogue
import Foundation
import RealityKit

/// The one 3D scene that every passport page is shown on.
///
/// A stage is built once, for the shape of the screen, and kept. Showing a different page never
/// creates or destroys a 3D view: the stage clears its items and brings the new page's items in.
///
/// How items arrive: each starts fully past the screen edge on its own lane, is slid onto the
/// page as a kinematic body (moved along a fixed path that walls cannot stop), and is let go as an
/// ordinary physics body once it is fully on the page. The walls never open, so nothing can be
/// left behind off-screen, and an item that ever escapes is slid back in from the nearest edge.
@MainActor
public final class PageStage {
  public enum Phase: String, Sendable {
    /// No items.
    case empty
    /// Asked to bring items in, waiting out the short delay after the page turn.
    case waiting
    /// Items are sliding in.
    case arriving
    /// Every item is on the page and free.
    case live
  }

  public let root = Entity()
  /// The page's size in metres. Its shape matches the screen, so the walls sit at the screen edges.
  public let page: SIMD2<Float>
  public let metrics = PageMetrics()
  public private(set) var phase = Phase.empty
  public private(set) var physics: PagePhysics
  let motion: MotionSource

  /// Width of every page in metres. The height follows the screen's shape.
  public nonisolated static let pageWidth: Float = 0.3
  /// A narrow field of view keeps the view close to straight-on, like a page held in the hand.
  nonisolated static let fieldOfView: Float = 18
  /// Thickness of the invisible walls, so a hard shake can't push anything through.
  nonisolated static let wallThickness: Float = 0.3
  /// How far past an edge an item may sit (contact slop) and still count as on the page.
  nonisolated static let edgeTolerance: Float = 0.003
  /// How far outside the page an item must be to count as escaped.
  nonisolated static let escapeMargin: Float = 0.02
  /// Seconds an item may sit wedged just past an edge before it is slid back in.
  nonisolated static let wedgedGrace: Double = 0.3
  nonisolated static let itemPrefix = "item:"

  private var items: [StageItem] = []
  private var queue: [Queued] = []
  /// Seconds of page time: the sum of rendered frame times since the stage was made.
  public private(set) var clock: Double = 0
  /// Frames rendered since the stage was made.
  public private(set) var frameCount = 0
  private var askedAt: Double?
  private var arrivalBegins: Double?
  private var side = EntrySide.right
  private var counters = Counters()
  private var drift = DriftWatch()
  private var frames = FrameWatch()
  private var lastPublish: Double = 0
  /// The strongest motion push since the last reading (x, z sideways; y upward toss).
  private var peakMotion = SIMD3<Float>.zero
  private var surface: Entity?
  var frameUpdates: EventSubscription?

  /// The page size for a screen of the given width-to-height ratio.
  public nonisolated static func pageSize(aspect: Float) -> SIMD2<Float> {
    let aspect = aspect > 0 ? aspect : 0.46
    return [pageWidth, pageWidth / aspect]
  }

  public init(page: SIMD2<Float>, physics: PagePhysics = .standard, motion: MotionSource = .shared) {
    self.page = page
    self.physics = physics
    self.motion = motion
    root.name = "page-root"
    root.components.set(PhysicsSimulationComponent())
    setGravity()
    root.addChild(PageStageGeometry.floor(page))
    for wall in PageStageGeometry.walls(page) { root.addChild(wall) }
    root.addChild(PageStageGeometry.camera(page))
    root.addChild(PageStageGeometry.light())
    setSurface(PageStageGeometry.plainSurface(page))
    motion.configure(physics)
  }

  // MARK: - Controls

  /// Starts reading tilt. Pair with ``stop()``.
  public func start() { motion.start() }

  /// Stops reading tilt.
  public func stop() { motion.stop() }

  /// Replaces what is printed on the page. The surface is flat at the floor and never moves.
  public func setSurface(_ entity: Entity) {
    surface?.removeFromParent()
    entity.name = "page-surface"
    root.addChild(entity)
    surface = entity
  }

  /// Clears the page and brings `collectibles` in from `side`, after the physics settings'
  /// entry delay unless another is given.
  public func arrive(_ collectibles: [Collectible], from side: EntrySide, delay: Double? = nil) {
    clear()
    self.side = side
    let slots = ArrivalPlan.slots(count: collectibles.count, page: page, side: side, physics: physics)
    queue = zip(slots, collectibles).map { slot, collectible in
      Queued(slot: slot, collectible: collectible, id: "\(collectible.id)#\(slot.index)")
    }
    askedAt = clock
    arrivalBegins = clock + (delay ?? physics.entryDelay)
    counters = Counters()
    frames = FrameWatch()
    phase = queue.isEmpty ? .empty : .waiting
    publish()
  }

  /// Removes every item at once. Resting positions are never kept.
  public func clear() {
    for item in items { item.entity.removeFromParent() }
    items = []
    queue = []
    askedAt = nil
    arrivalBegins = nil
    drift = DriftWatch()
    phase = .empty
    publish()
  }

  /// Applies new physics settings to the page and every item on it.
  public func apply(_ physics: PagePhysics) {
    guard physics != self.physics else { return }
    self.physics = physics
    motion.configure(physics)
    setGravity()
    for item in items {
      guard var body = item.entity.components[PhysicsBodyComponent.self] else { continue }
      PlaceholderModels.apply(physics, to: &body)
      item.entity.components.set(body)
    }
  }

  /// The page's numbers as of this frame.
  public func currentReading() -> PageReading {
    var reading = PageReading()
    reading.items = items.count + queue.count
    reading.waiting = queue.count
    for item in items {
      switch item.state {
      case .sliding: reading.sliding += 1
      case .free: if isOnPage(item) { reading.onPage += 1 } else { reading.offPage += 1 }
      }
    }
    reading.escapes = counters.escapes
    reading.seenAppearing = counters.seenAppearing
    reading.wrongSide = counters.wrongSide
    reading.arrivalSeconds = counters.arrivalSeconds
    reading.restingDriftMillimetres = drift.lastMillimetres
    reading.driftWindows = drift.windows
    reading.droppedFramesPerSecond = frames.droppedPerSecond
    reading.framesPerSecond = frames.framesPerSecond
    reading.peakToss = Double(peakMotion.y / TiltGravity.g)
    reading.peakPush = Double(simd_length(SIMD2(peakMotion.x, peakMotion.z)) / TiltGravity.g)
    reading.side = askedAt == nil && items.isEmpty ? nil : side
    return reading
  }

  // MARK: - Every frame

  /// Advances the page by one rendered frame. Called from the scene's update event.
  func tick(deltaTime: Float) {
    guard deltaTime > 0 else { return }
    clock += Double(deltaTime)
    frameCount += 1
    frames.record(deltaTime)
    spawnDueItems()
    guideSlidingItems(deltaTime: deltaTime)
    applyTilt()
    rescueEscapedItems()
    updatePhase()
    watchDrift()
    if clock - lastPublish >= 0.25 { publish() }
  }

  private func spawnDueItems() {
    guard let begins = arrivalBegins else { return }
    while let next = queue.first, clock - begins >= next.slot.startTime {
      queue.removeFirst()
      spawn(next)
    }
  }

  private func spawn(_ queued: Queued) {
    let entity = PlaceholderModels.entity(for: queued.collectible, physics: physics)
    entity.name = Self.itemPrefix + queued.id
    let extents = entity.visualBounds(relativeTo: nil).extents
    let reach = max(simd_length(extents) / 2, 0.01)
    entity.orientation = simd_quatf(angle: Float(queued.slot.index) * 0.9, axis: [0, 1, 0])
    let item = StageItem(id: queued.id, entity: entity, reach: reach)
    startSliding(item, slot: queued.slot, side: side)
    root.addChild(entity)
    items.append(item)
    let bounds = entity.visualBounds(relativeTo: root)
    if side == .right ? bounds.min.x < page.x / 2 : bounds.max.x > -page.x / 2 { counters.seenAppearing += 1 }
    if (entity.position(relativeTo: root).x > 0) != (side == .right) { counters.wrongSide += 1 }
  }

  /// Puts an item just past the `side` edge and slides it in as a kinematic body.
  private func startSliding(_ item: StageItem, slot: ArrivalSlot, side: EntrySide) {
    item.entity.position = ArrivalPlan.start(for: slot, reach: item.reach, page: page, side: side)
    setMode(.kinematic, on: item.entity)
    item.entity.components.set(PhysicsMotionComponent(linearVelocity: slot.velocity, angularVelocity: slot.slideSpin))
    item.state = .sliding(slot, side)
    item.lastX = nil
  }

  private func guideSlidingItems(deltaTime: Float) {
    let half = page.x / 2 - 0.002
    for item in items {
      guard case .sliding(let slot, let side) = item.state else { continue }
      let x = item.entity.position(relativeTo: root).x
      // If the engine doesn't move kinematic bodies by their velocity, move them by hand.
      if let lastX = item.lastX, abs(x - lastX) < 1e-6 {
        item.entity.position += slot.velocity * deltaTime
      }
      item.lastX = item.entity.position(relativeTo: root).x
      let bounds = item.entity.visualBounds(relativeTo: root)
      let fullyOn = bounds.min.x > -half && bounds.max.x < half
      // An item wider than the page can never be fully on it: let it go once it is centred.
      let pastCentre = side == .right ? bounds.center.x <= 0 : bounds.center.x >= 0
      if fullyOn || pastCentre { release(item, slot: slot) }
    }
  }

  private func release(_ item: StageItem, slot: ArrivalSlot) {
    setMode(.dynamic, on: item.entity)
    item.entity.components.set(PhysicsMotionComponent(linearVelocity: slot.velocity, angularVelocity: slot.releaseSpin))
    item.state = .free
  }

  /// Pushes every free item by the tilt. Does nothing while the phone is still, so resting items
  /// can sleep. (Changing the scene's gravity would not wake sleeping items.)
  private func applyTilt() {
    let push = motion.push * physics.gravityScale
    peakMotion = SIMD3(
      max(abs(push.x), peakMotion.x), max(push.y, peakMotion.y), max(abs(push.z), peakMotion.z))
    guard push != .zero else { return }
    for item in items where item.state.isFree {
      guard let body = item.entity.components[PhysicsBodyComponent.self] else { continue }
      item.entity.addForce(push * body.massProperties.mass, relativeTo: root)
    }
  }

  /// Slides back in any item that is off the page: at once if it is well clear of the walls, or
  /// after a moment if it is wedged into one. "Off the page" is the same test the measurements use,
  /// so an item can never be counted off the page without being rescued.
  private func rescueEscapedItems() {
    let limit = page / 2 + Self.escapeMargin
    let ceiling = PageStageGeometry.wallHeight(page) + 0.05
    for item in items where item.state.isFree {
      let p = item.entity.position(relativeTo: root)
      if isOnPage(item) {
        item.offPageSince = nil
        continue
      }
      let clear = abs(p.x) > limit.x || abs(p.z) > limit.y || p.y < -0.03 || p.y > ceiling
      let since = item.offPageSince ?? clock
      item.offPageSince = since
      guard clear || clock - since >= Self.wedgedGrace else { continue }
      item.offPageSince = nil
      counters.escapes += 1
      let edge: EntrySide = p.x >= 0 ? .right : .left
      let laneLimit = page.y / 2 - ArrivalPlan.maxReach
      let slot = ArrivalSlot(
        index: 0, startTime: 0, lane: min(max(p.z, -laneLimit), laneLimit),
        velocity: [-edge.sign * physics.entrySpeed, 0, 0], slideSpin: .zero, releaseSpin: .zero)
      item.entity.orientation = simd_quatf(angle: 0, axis: [0, 1, 0])
      startSliding(item, slot: slot, side: edge)
    }
  }

  private func updatePhase() {
    switch phase {
    case .waiting:
      if !items.isEmpty { phase = .arriving }
    case .arriving:
      guard queue.isEmpty, items.allSatisfy(\.state.isFree) else { return }
      phase = .live
      if let askedAt { counters.arrivalSeconds = clock - askedAt }
    case .empty, .live:
      break
    }
  }

  private func watchDrift() {
    let calm = phase == .live && motion.push == .zero && items.allSatisfy(\.state.isFree)
    drift.update(calm: calm, clock: clock, positions: positions)
  }

  private var positions: [String: SIMD3<Float>] {
    Dictionary(items.map { ($0.id, $0.entity.position(relativeTo: root)) }, uniquingKeysWith: { first, _ in first })
  }

  private func publish() {
    lastPublish = clock
    metrics.reading = currentReading()
    peakMotion = .zero
  }

  // MARK: - Helpers

  /// Whether an item is between the walls. The walls are solid and sit at the screen edges, so an
  /// item whose centre is inside them is on the page. (A rotated item's visual bounds are a loose
  /// box that pokes past the walls, so they can't be used for this.)
  private func isOnPage(_ item: StageItem) -> Bool {
    let p = item.entity.position(relativeTo: root)
    let half = page / 2 + Self.edgeTolerance
    return abs(p.x) <= half.x && abs(p.z) <= half.y && p.y > -0.03
  }

  private func setMode(_ mode: PhysicsBodyMode, on entity: ModelEntity) {
    guard var body = entity.components[PhysicsBodyComponent.self] else { return }
    body.mode = mode
    // Continuous collision detection only works on dynamic bodies; PhysX warns otherwise.
    body.isContinuousCollisionDetectionEnabled = mode == .dynamic
    entity.components.set(body)
  }

  private func setGravity() {
    var simulation = root.components[PhysicsSimulationComponent.self] ?? PhysicsSimulationComponent()
    simulation.gravity = [0, -TiltGravity.g * physics.gravityScale, 0]
    root.components.set(simulation)
  }

  private struct Queued {
    var slot: ArrivalSlot
    var collectible: Collectible
    var id: String
  }

  private struct Counters {
    var escapes = 0
    var seenAppearing = 0
    var wrongSide = 0
    var arrivalSeconds: Double?
  }
}

/// One item on the stage.
@MainActor
private final class StageItem {
  enum State {
    case sliding(ArrivalSlot, EntrySide)
    case free

    var isFree: Bool {
      if case .free = self { return true }
      return false
    }
  }

  let id: String
  let entity: ModelEntity
  /// Distance from its centre to its furthest corner, in any orientation.
  let reach: Float
  var state = State.free
  var lastX: Float?
  /// Page time when it was first seen off the page, while it stays there.
  var offPageSince: Double?

  init(id: String, entity: ModelEntity, reach: Float) {
    self.id = id
    self.entity = entity
    self.reach = reach
  }
}
