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

  @Test("Items start inside the page at the entry edge and slide away from it", arguments: [0, 1, 7, 29])
  func entryFromTheSide(index: Int) {
    for edge in [HorizontalEdge.trailing, .leading] {
      let entry = PageSceneView.entry(index: index, page: page, edge: edge, speed: 0.9)
      #expect(abs(entry.position.x) < page.x / 2, "inside the side walls")
      #expect(abs(entry.position.x) > page.x / 4, "near the edge, not the middle")
      #expect(abs(entry.position.z) < page.y / 2, "inside the top and bottom walls")
      #expect(entry.position.y > 0.045, "clear of the floor, even for a standing miniature")
      if edge == .trailing {
        #expect(entry.position.x > 0 && entry.velocity.x < 0)
      } else {
        #expect(entry.position.x < 0 && entry.velocity.x > 0)
      }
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
