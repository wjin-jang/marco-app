import Foundation
import RealityKit

/// The fixed parts of the stage: floor, walls, camera, light and plain paper.
@MainActor
enum PageStageGeometry {
  /// Distance from the page up to the camera, so the page exactly fills the screen's height.
  static func cameraDistance(_ page: SIMD2<Float>) -> Float {
    (page.y / 2) / tan(PageStage.fieldOfView / 2 * .pi / 180)
  }

  /// Height of the walls and lid: well above anything that bounces, below the camera.
  static func wallHeight(_ page: SIMD2<Float>) -> Float {
    min(0.4, cameraDistance(page) * 0.5)
  }

  /// The invisible floor items rest on. Thick, so nothing can be pushed through it; its top is
  /// at y = 0, where the printed surface lies.
  static func floor(_ page: SIMD2<Float>) -> Entity {
    let margin = 4 * PageStage.wallThickness
    let floor = Entity()
    floor.name = "page-floor"
    floor.position = [0, -0.15, 0]
    floor.components.set(CollisionComponent(shapes: [.generateBox(size: [page.x + margin, 0.3, page.y + margin])]))
    floor.components.set(PhysicsBodyComponent(mode: .static))
    return floor
  }

  /// Four walls exactly at the screen edges and a lid above. Always closed: arriving items are
  /// kinematic and pass through them; free items never can.
  static func walls(_ page: SIMD2<Float>) -> [Entity] {
    let height = wallHeight(page)
    let thickness = PageStage.wallThickness
    let half = page / 2
    let long = page.x + 2 * thickness
    let specs: [(size: SIMD3<Float>, position: SIMD3<Float>)] = [
      ([long, height, thickness], [0, height / 2, -half.y - thickness / 2]),
      ([long, height, thickness], [0, height / 2, half.y + thickness / 2]),
      ([thickness, height, page.y], [-half.x - thickness / 2, height / 2, 0]),
      ([thickness, height, page.y], [half.x + thickness / 2, height / 2, 0]),
      ([long, thickness, page.y + 2 * thickness], [0, height + thickness / 2, 0]),
    ]
    return specs.map { spec in
      let wall = Entity()
      wall.name = "page-wall"
      wall.position = spec.position
      wall.components.set(CollisionComponent(shapes: [.generateBox(size: spec.size)]))
      wall.components.set(PhysicsBodyComponent(mode: .static))
      return wall
    }
  }

  /// Looks straight down from just far enough that the page exactly fills the screen.
  static func camera(_ page: SIMD2<Float>) -> Entity {
    let camera = PerspectiveCamera()
    camera.camera.fieldOfViewInDegrees = PageStage.fieldOfView
    camera.camera.fieldOfViewOrientation = .vertical
    camera.position = [0, cameraDistance(page), 0]
    camera.look(at: .zero, from: camera.position, upVector: [0, 0, -1], relativeTo: nil)
    return camera
  }

  static func light() -> Entity {
    let light = DirectionalLight()
    light.light.intensity = 3_000
    light.look(at: .zero, from: [0.2, 1, 0.3], relativeTo: nil)
    return light
  }

  /// Unprinted paper, the colour of the passport's pages.
  static func plainSurface(_ page: SIMD2<Float>) -> Entity {
    let mesh = MeshResource.generatePlane(width: page.x, depth: page.y)
    return ModelEntity(mesh: mesh, materials: [UnlitMaterial(color: .init(white: 0.95, alpha: 1))])
  }
}

/// Measures how far items move while the phone is still and nothing is arriving.
struct DriftWatch {
  /// Seconds of stillness before measuring starts, so items can finish rolling.
  static let settle: Double = 1
  /// Length of one measuring window.
  static let window: Double = 3

  private(set) var lastMillimetres: Double?
  private(set) var windows = 0
  private var calmSince: Double?
  private var windowStart: Double?
  private var origins: [String: SIMD3<Float>] = [:]
  private var furthest: Float = 0

  mutating func update(calm: Bool, clock: Double, positions: @autoclosure () -> [String: SIMD3<Float>]) {
    guard calm else {
      calmSince = nil
      windowStart = nil
      return
    }
    let since = calmSince ?? clock
    calmSince = since
    guard clock - since >= Self.settle else { return }
    let now = positions()
    guard let start = windowStart else {
      windowStart = clock
      origins = now
      furthest = 0
      return
    }
    for (id, position) in now {
      guard let origin = origins[id] else { continue }
      furthest = max(furthest, simd_distance(origin, position))
    }
    if clock - start >= Self.window {
      lastMillimetres = Double(furthest) * 1_000
      windows += 1
      windowStart = nil
    }
  }
}

/// Measures the frame rate and counts stutters: frames that took noticeably longer than usual.
///
/// "Usual" is the most common frame time, not the shortest. A page drawing steadily at 60 fps on a
/// 120 Hz screen has an occasional 1/120 s frame, and judging against that counted every normal
/// frame as dropped.
struct FrameWatch {
  /// Frame times rounded to the nearest 1/240 s, counted.
  private var histogram: [Int: Int] = [:]
  private var frames = 0
  private var elapsed: Double = 0
  private var stutters = 0

  mutating func record(_ deltaTime: Float) {
    let bucket = Int((Double(deltaTime) * 240).rounded())
    histogram[bucket, default: 0] += 1
    frames += 1
    elapsed += Double(deltaTime)
    if frames > 10, Double(deltaTime) > usualFrameTime * 1.5 { stutters += 1 }
  }

  /// The most common frame time, in seconds.
  var usualFrameTime: Double {
    guard let mode = histogram.max(by: { $0.value < $1.value })?.key, mode > 0 else { return 1 / 60 }
    return Double(mode) / 240
  }

  var framesPerSecond: Double {
    elapsed > 0 ? Double(frames) / elapsed : 0
  }

  var droppedPerSecond: Double {
    elapsed > 0 ? Double(stutters) / elapsed : 0
  }
}
