import Catalogue
import RealityKit
import SwiftUI

/// Builds the plain primitive that stands in for a collectible until its handmade model exists.
/// Boxes, spheres, cylinders and flat cards only: no generated art, ever.
public enum PlaceholderModels {
  @MainActor
  public static func entity(for collectible: Collectible, physics: PagePhysics = .standard) -> ModelEntity {
    let material = SimpleMaterial(color: color(for: collectible.kind), roughness: 0.6, isMetallic: false)
    let mesh: MeshResource
    let shape: ShapeResource
    // A small white primitive on one side, so spinning and rolling are visible from above.
    let marker: (mesh: MeshResource, position: SIMD3<Float>)
    switch collectible.model.placeholder {
    case .box:
      let size: SIMD3<Float> = [0.05, 0.012, 0.05]
      mesh = .generateBox(size: size, cornerRadius: 0.004)
      shape = .generateBox(size: size)
      marker = (.generateBox(size: [0.012, 0.002, 0.012]), [0.013, 0.007, 0.013])
    case .sphere:
      mesh = .generateSphere(radius: 0.025)
      shape = .generateSphere(radius: 0.025)
      marker = (.generateSphere(radius: 0.008), [0, 0.021, 0])
    case .cylinder:
      mesh = .generateCylinder(height: 0.09, radius: 0.018)
      shape = .generateBox(size: [0.036, 0.09, 0.036])
      marker = (.generateBox(size: [0.03, 0.006, 0.008]), [0, 0.046, 0])
    case .card:
      // 5 mm thick: thinner collision shapes jitter against the floor.
      let size: SIMD3<Float> = [0.07, 0.005, 0.05]
      mesh = .generateBox(size: size)
      shape = .generateBox(size: size)
      marker = (.generateBox(size: [0.02, 0.001, 0.02]), [0.02, 0.003, 0.01])
    }
    let entity = ModelEntity(mesh: mesh, materials: [material])
    entity.name = collectible.id
    let markerEntity = ModelEntity(
      mesh: marker.mesh,
      materials: [SimpleMaterial(color: .white, roughness: 0.5, isMetallic: false)]
    )
    markerEntity.position = marker.position
    entity.addChild(markerEntity)
    entity.components.set(CollisionComponent(shapes: [shape]))
    var body = PhysicsBodyComponent(
      // Derive inertia from the shape. `PhysicsMassProperties(mass:)` alone uses an inertia of 0.1,
      // thousands of times too large for a 5 cm object, which stops it from turning at all.
      massProperties: PhysicsMassProperties(shape: shape, mass: Float(collectible.model.massKilograms)),
      material: nil,
      mode: .dynamic
    )
    apply(physics, to: &body)
    // Small, fast objects otherwise tunnel through walls during a hard shake.
    body.isContinuousCollisionDetectionEnabled = true
    entity.components.set(body)
    return entity
  }

  /// Sets friction, bounce and damping from the page's physics settings.
  static func apply(_ physics: PagePhysics, to body: inout PhysicsBodyComponent) {
    body.material = .generate(
      staticFriction: physics.staticFriction,
      dynamicFriction: physics.dynamicFriction,
      restitution: physics.restitution
    )
    body.linearDamping = physics.linearDamping
    body.angularDamping = physics.angularDamping
  }

  /// Flat colours per kind, so placeholders are easy to tell apart.
  static func color(for kind: CollectibleKind) -> SimpleMaterial.Color {
    switch kind {
    case .pin: .systemRed
    case .badge: .systemBlue
    case .miniature: .systemGray
    case .sticker: .systemYellow
    }
  }
}
