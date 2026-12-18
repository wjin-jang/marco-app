import Catalogue
import RealityKit
import Testing

@testable import PassportUI

@Suite("Placeholder models")
struct PlaceholderModelsTests {
  @Test(
    "Inertia matches each placeholder's real size, so objects can spin and roll", arguments: PlaceholderShape.allCases)
  @MainActor
  func inertiaIsRealistic(shape: PlaceholderShape) throws {
    let item = Collectible(
      id: "test",
      name: "Test",
      kind: .pin,
      center: Coordinate(latitude: 0, longitude: 0),
      radiusMeters: 50,
      summary: "Test",
      rarity: .common,
      cityID: "test",
      model: ModelReference(placeholder: shape)
    )
    let body = try #require(PlaceholderModels.entity(for: item).components[PhysicsBodyComponent.self])
    let inertia = body.massProperties.inertia
    // A 20 g object a few centimetres across has inertia around 1e-5 kg·m².
    #expect(inertia.max() < 1e-4, "\(inertia)")
    #expect(inertia.min() > 0)
  }
}
