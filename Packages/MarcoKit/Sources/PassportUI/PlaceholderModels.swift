import Catalogue
import RealityKit
import SwiftUI

/// Builds the plain primitive that stands in for a collectible until its handmade model exists.
/// Boxes, spheres, cylinders and flat cards only: no generated art, ever.
public enum PlaceholderModels {
  @MainActor
  public static func entity(for collectible: Collectible) -> ModelEntity {
    let material = SimpleMaterial(color: color(for: collectible.kind), roughness: 0.6, isMetallic: false)
    let mesh: MeshResource
    let shape: ShapeResource
    switch collectible.model.placeholder {
    case .box:
      let size: SIMD3<Float> = [0.05, 0.012, 0.05]
      mesh = .generateBox(size: size, cornerRadius: 0.004)
      shape = .generateBox(size: size)
    case .sphere:
      mesh = .generateSphere(radius: 0.025)
      shape = .generateSphere(radius: 0.025)
    case .cylinder:
      mesh = .generateCylinder(height: 0.09, radius: 0.018)
      shape = .generateBox(size: [0.036, 0.09, 0.036])
    case .card:
      let size: SIMD3<Float> = [0.07, 0.003, 0.05]
      mesh = .generateBox(size: size)
      shape = .generateBox(size: size)
    }
    let entity = ModelEntity(mesh: mesh, materials: [material])
    entity.name = collectible.id
    entity.components.set(CollisionComponent(shapes: [shape]))
    entity.components.set(
      PhysicsBodyComponent(
        massProperties: .init(mass: Float(collectible.model.massKilograms)),
        material: .generate(staticFriction: 0.6, dynamicFriction: 0.5, restitution: 0.3),
        mode: .dynamic
      )
    )
    return entity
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
