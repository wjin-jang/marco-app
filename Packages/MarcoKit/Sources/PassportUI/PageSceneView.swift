import Catalogue
import RealityKit
import SwiftUI

/// One passport page as a 3D physics scene: a flat surface seen from above, invisible walls at the
/// edges, and collectibles dropped in from above. Tilting the phone moves gravity.
///
/// Scaffold version: drop-in and tilt only. Explore, drag-to-stand and stickers come in milestone 3.
public struct PageSceneView: View {
  public var collectibles: [Collectible]
  @State private var motion = MotionGravity()

  /// Page size in metres: a portrait sheet roughly the shape of a phone screen.
  static let pageSize: SIMD2<Float> = [0.3, 0.6]

  public init(collectibles: [Collectible]) {
    self.collectibles = collectibles
  }

  public var body: some View {
    RealityView { content in
      content.camera = .virtual
      let root = Entity()
      root.name = "page-root"
      root.components.set(PhysicsSimulationComponent())
      root.addChild(Self.makeSurface())
      for wall in Self.makeWalls() { root.addChild(wall) }
      root.addChild(Self.makeCamera())
      root.addChild(Self.makeLight())
      Self.sync(collectibles, into: root)
      content.add(root)
    } update: { content in
      guard let root = content.entities.first(where: { $0.name == "page-root" }) else { return }
      // Items collected while the page is open drop in live.
      Self.sync(collectibles, into: root)
      var simulation = root.components[PhysicsSimulationComponent.self] ?? PhysicsSimulationComponent()
      simulation.gravity = motion.sceneGravity
      root.components.set(simulation)
    }
    .onAppear { motion.start() }
    .onDisappear { motion.stop() }
    .accessibilityLabel("Page with \(collectibles.count) collectibles")
  }

  /// Adds entities for collectibles not yet on the page and removes ones no longer there.
  private static func sync(_ collectibles: [Collectible], into root: Entity) {
    let wanted = Set(collectibles.map(\.id))
    for child in root.children where child.components.has(PhysicsBodyComponent.self) && child.name.hasPrefix(itemPrefix)
    {
      if !wanted.contains(String(child.name.dropFirst(itemPrefix.count))) { child.removeFromParent() }
    }
    let present = Set(root.children.map(\.name))
    for (index, item) in collectibles.enumerated() where !present.contains(itemPrefix + item.id) {
      let entity = PlaceholderModels.entity(for: item)
      entity.name = itemPrefix + item.id
      entity.position = dropPosition(index: index, count: collectibles.count)
      entity.orientation = simd_quatf(angle: Float(index) * 0.7, axis: simd_normalize([1, 1, 0.3]))
      root.addChild(entity)
    }
  }

  private static let itemPrefix = "item:"

  private static func dropPosition(index: Int, count: Int) -> SIMD3<Float> {
    // A loose spiral so items don't stack perfectly on the way down.
    let angle = Float(index) * 2.4
    let radius = min(Float(index) * 0.012, 0.1)
    return [cos(angle) * radius, 0.15 + Float(index) * 0.03, sin(angle) * radius * 2]
  }

  private static func makeSurface() -> Entity {
    let size: SIMD3<Float> = [pageSize.x, 0.01, pageSize.y]
    let surface = ModelEntity(
      mesh: .generateBox(size: size),
      materials: [SimpleMaterial(color: .init(white: 0.95, alpha: 1), roughness: 0.9, isMetallic: false)]
    )
    surface.position = [0, -0.005, 0]
    surface.components.set(CollisionComponent(shapes: [.generateBox(size: size)]))
    surface.components.set(PhysicsBodyComponent(mode: .static))
    return surface
  }

  private static func makeWalls() -> [Entity] {
    let height: Float = 0.5
    let thickness: Float = 0.02
    let halfX = pageSize.x / 2
    let halfZ = pageSize.y / 2
    let specs: [(SIMD3<Float>, SIMD3<Float>)] = [
      ([pageSize.x, height, thickness], [0, height / 2, -halfZ - thickness / 2]),
      ([pageSize.x, height, thickness], [0, height / 2, halfZ + thickness / 2]),
      ([thickness, height, pageSize.y], [-halfX - thickness / 2, height / 2, 0]),
      ([thickness, height, pageSize.y], [halfX + thickness / 2, height / 2, 0]),
      ([pageSize.x, thickness, pageSize.y], [0, height, 0]),  // lid, so a hard shake can't throw items out
    ]
    return specs.map { size, position in
      let wall = Entity()
      wall.position = position
      wall.components.set(CollisionComponent(shapes: [.generateBox(size: size)]))
      wall.components.set(PhysicsBodyComponent(mode: .static))
      return wall
    }
  }

  private static func makeCamera() -> Entity {
    let camera = PerspectiveCamera()
    camera.camera.fieldOfViewInDegrees = 50
    camera.position = [0, 0.68, 0]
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
