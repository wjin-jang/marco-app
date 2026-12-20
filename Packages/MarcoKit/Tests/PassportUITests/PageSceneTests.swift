import Catalogue
import Collection
import Foundation
import RealityKit
import SwiftUI
import Testing

@testable import PassportUI

@Suite("Page scene")
struct PageSceneTests {
  let page = SIMD2<Float>(0.3, 0.65)

  @Test("Items start hidden beyond the entry edge and are thrown onto the page", arguments: [0, 1, 7, 29])
  func entryFromTheSide(index: Int) {
    for edge in [HorizontalEdge.trailing, .leading] {
      let side: Float = edge == .trailing ? 1 : -1
      let entry = PageSceneView.entry(index: index, page: page, edge: edge, speed: 0.9)
      // The tallest placeholder, a 9 cm miniature, reaches about 5 cm from its centre.
      #expect(entry.position.x * side > page.x / 2 + 0.05, "fully off-screen, so it is never seen appearing")
      #expect(
        entry.position.x * side < page.x / 2 + PageSceneView.wallThickness - 0.05,
        "clear of the backstop behind the side wall")
      #expect(abs(entry.position.z) < page.y / 2, "inside the top and bottom walls")
      #expect(entry.position.y > 0.045, "clear of the floor, even for a standing miniature")
      #expect(entry.velocity.x * side < 0, "moving onto the page")
    }
  }

  @Test("Stamps go on a visit's first page only, with the country's art files")
  func surfaceArt() throws {
    var catalogue = try Catalogue.bundled()
    catalogue.countries[0].arrivalStampFile = "stamp-arrival.png"
    let code = catalogue.countries[0].code
    let arrival = Date(timeIntervalSince1970: 1_800_000_000)
    let first = VisitPage(visitID: UUID(), countryCode: code, arrival: arrival, departure: arrival + 86_400)
    var continuation = first
    continuation.continuationIndex = 1

    let art = PageSurfaceArt(page: first, catalogue: catalogue)
    #expect(art.countryName == catalogue.countries[0].name)
    #expect(art.arrival == arrival)
    #expect(art.departure == arrival + 86_400)
    #expect(art.arrivalStampFile == "stamp-arrival.png")

    let next = PageSurfaceArt(page: continuation, catalogue: catalogue)
    #expect(next.arrival == nil && next.departure == nil)
  }

  @Test("A missing art file falls back to the placeholder")
  func missingArt() {
    #expect(ArtImage.load("not-drawn-yet.png") == nil)
    #expect(ArtImage.load(nil) == nil)
  }
}
