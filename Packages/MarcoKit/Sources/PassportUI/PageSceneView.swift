import Catalogue
import RealityKit
import SwiftUI

/// One passport page as a 3D physics scene: a flat surface seen from above, invisible walls at the
/// edges, and collectibles that tumble in from the side once the page has turned, as if someone
/// slid them onto it. Tilting the phone moves them around.
///
/// Resting positions are not kept: each time the page becomes current, its items arrive afresh.
/// Scaffold version: explore, drag-to-stand and stickers come in milestone 3.
public struct PageSceneView: View {
  public var collectibles: [Collectible]
  /// The illustration and stamps printed on the page. `nil` shows plain paper.
  public var surface: PageSurfaceArt?
  /// Items only arrive while the page is the one on screen.
  public var isActive: Bool
  /// The side items slide in from: the side the page turned in from.
  public var entryEdge: HorizontalEdge
  public var physics: PagePhysics

  @State private var motion = MotionGravity()
  /// IDs of the items that have arrived so far, in arrival order.
  @State private var arrived: [String] = []
  @State private var applied = AppliedPhysics()

  /// Page width in metres. The height follows the screen's shape, so the page and its invisible
  /// walls line up exactly with the screen edges.
  static let pageWidth: Float = 0.3
  /// A narrow field of view keeps the view close to straight-on, like looking at a page in your hand,
  /// without the fisheye stretch of a wide lens near the edges.
  static let fieldOfView: Float = 18
  /// Gives the page turn time to finish before the first item arrives.
  static let turnSettleSeconds = 0.2

  public init(
    collectibles: [Collectible],
    surface: PageSurfaceArt? = nil,
    isActive: Bool = true,
    entryEdge: HorizontalEdge = .trailing,
    physics: PagePhysics = .standard
  ) {
    self.collectibles = collectibles
    self.surface = surface
    self.isActive = isActive
    self.entryEdge = entryEdge
    self.physics = physics
  }

  public var body: some View {
    GeometryReader { proxy in
      let aspect = proxy.size.height > 0 ? Float(proxy.size.width / proxy.size.height) : 0.46
      let page = SIMD2(Self.pageWidth, Self.pageWidth / aspect)
      scene(page: page, pointSize: proxy.size)
        // Rebuild the scene if the shape of the screen or what is printed on the page changes.
        .id(SceneKey(aspect: Int(aspect * 1_000), surface: surface))
    }
    .task(id: ArrivalKey(isActive: isActive, ids: collectibles.map(\.id))) { await bringItemsIn() }
    .onAppear {
      motion.configure(physics)
      motion.start()
    }
    .onDisappear { motion.stop() }
    .onChange(of: physics) { motion.configure(physics) }
    .accessibilityLabel("Page with \(collectibles.count) collectibles")
  }

  private struct SceneKey: Hashable {
    var aspect: Int
    var surface: PageSurfaceArt?
  }

  private struct ArrivalKey: Hashable {
    var isActive: Bool
    var ids: [String]
  }

  /// Scene state that SwiftUI must not observe: the physics settings the bodies already have, and
  /// the per-frame subscription that pushes items around as the phone tilts.
  private final class AppliedPhysics {
    var physics: PagePhysics?
    var frameUpdates: EventSubscription?
  }

  /// Where an item starts and how it moves as it arrives.
  struct Entry {
    var position: SIMD3<Float>
    var velocity: SIMD3<Float>
    var spin: SIMD3<Float>
  }

  /// Lets items arrive one after another while the page is current, and clears them when it is not.
  private func bringItemsIn() async {
    guard isActive else {
      arrived = []
      return
    }
    let ids = collectibles.map(\.id)
    arrived.removeAll { !ids.contains($0) }
    if arrived.isEmpty {
      try? await Task.sleep(for: .seconds(Self.turnSettleSeconds))
    }
    for id in ids where !arrived.contains(id) {
      guard !Task.isCancelled else { return }
      arrived.append(id)
      try? await Task.sleep(for: .seconds(physics.entryInterval))
    }
  }

  private func scene(page: SIMD2<Float>, pointSize: CGSize) -> some View {
    RealityView { content in
      content.camera = .virtual
      let root = Entity()
      root.name = "page-root"
      root.components.set(PhysicsSimulationComponent())
      root.addChild(Self.makeFloor(page))
      root.addChild(await PageSurfaceMesh.make(page: page, art: surface, pointSize: pointSize))
      for wall in Self.makeWalls(page) { root.addChild(wall) }
      root.addChild(Self.makeCamera(page))
      root.addChild(Self.makeLight())
      applied.physics = physics
      Self.setGravity(on: root, physics: physics)
      sync(into: root, page: page)
      content.add(root)
      // Tilt is applied as a force on each item every frame. Replacing the simulation's gravity
      // from SwiftUI 60 times a second made resting items jitter and the page flicker.
      let motion = motion
      let applied = applied
      applied.frameUpdates = content.subscribe(to: SceneEvents.Update.self) { _ in
        MainActor.assumeIsolated {
          Self.applyTilt(motion.sceneGravity, scale: applied.physics?.gravityScale ?? 1, in: root)
        }
      }
    } update: { content in
      guard let root = content.entities.first(where: { $0.name == "page-root" }) else { return }
      sync(into: root, page: page)
      if applied.physics != physics {
        applied.physics = physics
        for child in root.children where child.name.hasPrefix(Self.itemPrefix) {
          guard var body = child.components[PhysicsBodyComponent.self] else { continue }
          PlaceholderModels.apply(physics, to: &body)
          child.components.set(body)
        }
        Self.setGravity(on: root, physics: physics)
      }
    }
  }

  /// Straight-down gravity onto the page. Set only when the scene is built or the playground
  /// changes it; tilt is added per item by ``applyTilt(_:scale:in:)``.
  private static func setGravity(on root: Entity, physics: PagePhysics) {
    var simulation = root.components[PhysicsSimulationComponent.self] ?? PhysicsSimulationComponent()
    simulation.gravity = [0, -TiltGravity.g * physics.gravityScale, 0]
    root.components.set(simulation)
  }

  /// Pushes every item sideways by the tilt part of `sceneGravity`. Does nothing when the phone
  /// is held still, so resting items can go to sleep instead of jiggling.
  private static func applyTilt(_ sceneGravity: SIMD3<Float>, scale: Float, in root: Entity) {
    let sideways = SIMD3<Float>(sceneGravity.x, 0, sceneGravity.z) * scale
    guard sideways != .zero else { return }
    for child in root.children where child.name.hasPrefix(itemPrefix) {
      guard let item = child as? ModelEntity, let body = item.components[PhysicsBodyComponent.self] else { continue }
      item.addForce(sideways * body.massProperties.mass, relativeTo: nil)
    }
  }

  /// Adds entities for items that have just arrived and removes ones no longer on the page.
  private func sync(into root: Entity, page: SIMD2<Float>) {
    let wanted = Set(arrived)
    for child in root.children where child.name.hasPrefix(Self.itemPrefix) {
      if !wanted.contains(String(child.name.dropFirst(Self.itemPrefix.count))) { child.removeFromParent() }
    }
    let present = Set(root.children.map(\.name))
    let byID = Dictionary(collectibles.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    for (index, id) in arrived.enumerated() where !present.contains(Self.itemPrefix + id) {
      guard let item = byID[id] else { continue }
      let entity = PlaceholderModels.entity(for: item, physics: physics)
      entity.name = Self.itemPrefix + id
      let entry = Self.entry(index: index, page: page, edge: entryEdge, speed: physics.entrySpeed)
      entity.position = entry.position
      entity.orientation = simd_quatf(angle: Float(index) * 0.7, axis: simd_normalize([1, 1, 0.3]))
      entity.components.set(PhysicsMotionComponent(linearVelocity: entry.velocity, angularVelocity: entry.spin))
      root.addChild(entity)
    }
  }

  private static let itemPrefix = "item:"

  /// Just inside the entry edge, sliding across the page with a tumble, at a different height down
  /// the page each time.
  static func entry(index: Int, page: SIMD2<Float>, edge: HorizontalEdge, speed: Float) -> Entry {
    let side: Float = edge == .trailing ? 1 : -1
    let i = Float(index)
    // Spread items down the page in a repeating, uneven pattern.
    let down = ((i * 0.618).truncatingRemainder(dividingBy: 1) - 0.5) * 0.7 * page.y
    return Entry(
      position: [side * (page.x / 2 - 0.04), 0.06, down],
      velocity: [-side * speed, 0.1, sin(i * 1.7) * speed * 0.15],
      spin: [sin(i * 2.3) * 6, cos(i * 1.1) * 4, -side * 7]
    )
  }

  /// Distance from the page up to the camera.
  static func cameraDistance(_ page: SIMD2<Float>) -> Float {
    (page.y / 2) / tan(fieldOfView / 2 * .pi / 180)
  }

  /// Height of the invisible walls and lid: well above anything that bounces, below the camera.
  static func wallHeight(_ page: SIMD2<Float>) -> Float {
    min(0.4, cameraDistance(page) * 0.5)
  }

  /// The invisible floor items rest on. The visible surface is a separate, textured mesh.
  private static func makeFloor(_ page: SIMD2<Float>) -> Entity {
    // Thick, so nothing can be pushed through it. Its top is at y = 0.
    let size: SIMD3<Float> = [page.x + 0.6, 0.3, page.y + 0.6]
    let floor = Entity()
    floor.name = "page-floor"
    floor.position = [0, -0.15, 0]
    floor.components.set(CollisionComponent(shapes: [.generateBox(size: size)]))
    floor.components.set(PhysicsBodyComponent(mode: .static))
    return floor
  }

  /// Invisible walls at the screen edges, and a lid above where items start. Thick, so a hard
  /// shake can't push anything through them.
  private static func makeWalls(_ pageSize: SIMD2<Float>) -> [Entity] {
    let height = wallHeight(pageSize)
    let thickness: Float = 0.3
    let halfX = pageSize.x / 2
    let halfZ = pageSize.y / 2
    let longX = pageSize.x + 2 * thickness
    let specs: [(SIMD3<Float>, SIMD3<Float>)] = [
      ([longX, height, thickness], [0, height / 2, -halfZ - thickness / 2]),
      ([longX, height, thickness], [0, height / 2, halfZ + thickness / 2]),
      ([thickness, height, pageSize.y], [-halfX - thickness / 2, height / 2, 0]),
      ([thickness, height, pageSize.y], [halfX + thickness / 2, height / 2, 0]),
      ([longX, thickness, pageSize.y + 2 * thickness], [0, height + thickness / 2, 0]),
    ]
    return specs.map { size, position in
      let wall = Entity()
      wall.position = position
      wall.components.set(CollisionComponent(shapes: [.generateBox(size: size)]))
      wall.components.set(PhysicsBodyComponent(mode: .static))
      return wall
    }
  }

  /// Looks straight down from just far enough that the page exactly fills the screen.
  private static func makeCamera(_ page: SIMD2<Float>) -> Entity {
    let camera = PerspectiveCamera()
    camera.camera.fieldOfViewInDegrees = fieldOfView
    camera.camera.fieldOfViewOrientation = .vertical
    camera.position = [0, cameraDistance(page), 0]
    camera.look(at: .zero, from: camera.position, upVector: [0, 0, -1], relativeTo: nil)
    return camera
  }

  private static func makeLight() -> Entity {
    let light = DirectionalLight()
    light.light.intensity = 3_000
    light.look(at: .zero, from: [0.2, 1, 0.3], relativeTo: nil)
    return light
  }
}
