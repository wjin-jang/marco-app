import Catalogue
import Collection
import Foundation
import ImageIO
import RealityKit
import SwiftUI

/// What is printed on a page's surface: the country illustration and the arrival and departure
/// stamps. Items roll over it, because it is a texture on the page rather than a layer above it.
///
/// Every piece is a slot for Woojin's handmade art. Until a file exists, the page shows a plain
/// placeholder: a flat colour for the illustration, and a ruled box with typeset text for a stamp.
public struct PageSurfaceArt: Hashable, Sendable {
  public var countryName: String
  public var arrival: Date?
  public var departure: Date?
  public var illustrationFile: String?
  public var arrivalStampFile: String?
  public var departureStampFile: String?

  public init(
    countryName: String,
    arrival: Date? = nil,
    departure: Date? = nil,
    illustrationFile: String? = nil,
    arrivalStampFile: String? = nil,
    departureStampFile: String? = nil
  ) {
    self.countryName = countryName
    self.arrival = arrival
    self.departure = departure
    self.illustrationFile = illustrationFile
    self.arrivalStampFile = arrivalStampFile
    self.departureStampFile = departureStampFile
  }

  /// Stamps go on a visit's first page; continuation pages carry only the country.
  public init(page: VisitPage, catalogue: Catalogue) {
    let country = catalogue.country(code: page.countryCode)
    let isFirstPage = page.continuationIndex == 0
    self.init(
      countryName: country?.name ?? page.countryCode,
      arrival: isFirstPage ? page.arrival : nil,
      departure: isFirstPage ? page.departure : nil,
      illustrationFile: country?.illustrationFile,
      arrivalStampFile: country?.arrivalStampFile,
      departureStampFile: country?.departureStampFile
    )
  }
}

/// Loads a handmade art file bundled with the catalogue. Works on iOS and macOS alike.
enum ArtImage {
  static func load(_ fileName: String?) -> CGImage? {
    guard let fileName, let url = Catalogue.artURL(named: fileName),
      let source = CGImageSourceCreateWithURL(url as CFURL, nil)
    else { return nil }
    return CGImageSourceCreateImageAtIndex(source, 0, nil)
  }
}

/// The page surface drawn in SwiftUI, then rendered into the page's texture.
struct PageSurfaceView: View {
  var art: PageSurfaceArt?

  static let paper = Color(white: 0.95)

  var body: some View {
    ZStack(alignment: .top) {
      Self.paper
      if let illustration = ArtImage.load(art?.illustrationFile) {
        Image(decorative: illustration, scale: 1)
          .resizable()
          .scaledToFill()
      }
      if let art {
        VStack(spacing: 18) {
          Text(art.countryName)
            .font(.system(.headline, design: .serif))
            .foregroundStyle(.black.opacity(0.7))
          HStack(alignment: .top) {
            if let arrival = art.arrival {
              StampView(kind: .arrival, date: arrival, countryName: art.countryName, file: art.arrivalStampFile)
            }
            Spacer(minLength: 0)
            if let departure = art.departure {
              StampView(kind: .departure, date: departure, countryName: art.countryName, file: art.departureStampFile)
            }
          }
        }
        .padding(.top, 64)
        .padding(.horizontal, 28)
      }
    }
  }
}

/// One stamp: Woojin's handmade artwork with the date printed in its centre, or a placeholder.
///
/// Handmade stamps: a PNG with a transparent background, drawn at 3:2 (for example 600 × 400 px)
/// and leaving the middle clear for the date, which the app prints in.
struct StampView: View {
  enum Kind {
    case arrival
    case departure

    var title: String {
      switch self {
      case .arrival: "ARRIVED"
      case .departure: "DEPARTED"
      }
    }

    var ink: Color {
      switch self {
      case .arrival: Color(red: 0.16, green: 0.29, blue: 0.58)
      case .departure: Color(red: 0.62, green: 0.16, blue: 0.2)
      }
    }

    /// A slight, fixed angle, like a stamp pressed by hand.
    var angle: Angle {
      switch self {
      case .arrival: .degrees(-6)
      case .departure: .degrees(5)
      }
    }
  }

  static let size = CGSize(width: 132, height: 88)

  var kind: Kind
  var date: Date
  var countryName: String
  var file: String?

  var body: some View {
    ZStack {
      if let artwork = ArtImage.load(file) {
        Image(decorative: artwork, scale: 1)
          .resizable()
          .scaledToFit()
      } else {
        placeholder
      }
      Text(date.formatted(.dateTime.day(.twoDigits).month(.abbreviated).year()).uppercased())
        .font(.system(size: 13, weight: .bold, design: .monospaced))
    }
    .frame(width: Self.size.width, height: Self.size.height)
    .foregroundStyle(kind.ink)
    .opacity(0.85)
    .rotationEffect(kind.angle)
  }

  /// A plain ruled box with typeset text. Not art: it marks where the handmade stamp will go.
  private var placeholder: some View {
    ZStack {
      RoundedRectangle(cornerRadius: 8).strokeBorder(lineWidth: 2.5)
      RoundedRectangle(cornerRadius: 5).strokeBorder(lineWidth: 1).padding(5)
      VStack {
        Text(kind.title).font(.system(size: 11, weight: .heavy)).tracking(2)
        Spacer()
        Text(countryName.uppercased()).font(.system(size: 9, weight: .semibold)).lineLimit(1)
      }
      .padding(.vertical, 11)
      .padding(.horizontal, 10)
    }
  }
}

/// Builds the flat, textured mesh that shows the page surface.
enum PageSurfaceMesh {
  /// RealityKit puts texture coordinate v = 0 at the bottom of an image. If stamps ever show up
  /// upside down, flip this.
  static let textureOriginIsBottom = true

  @MainActor
  static func make(page: SIMD2<Float>, art: PageSurfaceArt?, pointSize: CGSize) async -> Entity {
    let entity = ModelEntity()
    entity.name = "page-surface"
    if let mesh = try? mesh(page: page) {
      entity.model = ModelComponent(mesh: mesh, materials: [await material(art: art, pointSize: pointSize)])
    }
    return entity
  }

  /// A rectangle covering the page in the x/z plane, top of the screen at -z, facing up.
  /// Wound both ways so it shows whichever way RealityKit culls.
  private static func mesh(page: SIMD2<Float>) throws -> MeshResource {
    let halfX = page.x / 2
    let halfZ = page.y / 2
    var descriptor = MeshDescriptor(name: "page-surface")
    descriptor.positions = MeshBuffers.Positions([
      [-halfX, 0, -halfZ], [halfX, 0, -halfZ], [halfX, 0, halfZ], [-halfX, 0, halfZ],
    ])
    descriptor.normals = MeshBuffers.Normals(Array(repeating: [0, 1, 0], count: 4))
    let top: Float = textureOriginIsBottom ? 1 : 0
    let bottom: Float = 1 - top
    descriptor.textureCoordinates = MeshBuffers.TextureCoordinates([
      [0, top], [1, top], [1, bottom], [0, bottom],
    ])
    descriptor.primitives = .triangles([0, 3, 2, 0, 2, 1, 0, 2, 3, 0, 1, 2])
    return try MeshResource.generate(from: [descriptor])
  }

  @MainActor
  private static func material(art: PageSurfaceArt?, pointSize: CGSize) async -> any RealityKit.Material {
    let plain = UnlitMaterial(color: .init(white: 0.95, alpha: 1))
    guard pointSize.width > 0, pointSize.height > 0 else { return plain }
    let renderer = ImageRenderer(
      content: PageSurfaceView(art: art)
        .frame(width: pointSize.width, height: pointSize.height)
        .environment(\.colorScheme, .light)
    )
    renderer.scale = 2
    guard let image = renderer.cgImage,
      let texture = try? await TextureResource(image: image, options: .init(semantic: .color))
    else { return plain }
    var material = UnlitMaterial()
    material.color = .init(tint: .white, texture: .init(texture))
    return material
  }
}
