import Catalogue
import Foundation
import SwiftData
import Testing

@testable import Collection

@Suite("Passport book")
struct PassportBookTests {
  let catalogue = try! Catalogue.bundled()
  let start = Date(timeIntervalSince1970: 1_800_000_000)

  @Test("Arriving opens a page; departing dates it")
  func arriveAndDepart() {
    var book = PassportBook()
    book.arrive(in: "GB", at: start, catalogue: catalogue)
    book.depart(from: "GB", at: start + 3_600)
    #expect(book.pages.count == 1)
    #expect(book.pages[0].departure == start + 3_600)
  }

  @Test("Countries not in the catalogue are ignored")
  func unknownCountryIgnored() {
    var book = PassportBook()
    book.arrive(in: "US", at: start, catalogue: catalogue)
    #expect(book.pages.isEmpty)
  }

  @Test("Every return to a country gets a new page")
  func returnVisitGetsNewPage() {
    var book = PassportBook()
    book.arrive(in: "GB", at: start, catalogue: catalogue)
    book.depart(from: "GB", at: start + 10)
    book.arrive(in: "GB", at: start + 20, catalogue: catalogue)
    #expect(book.pages.count == 2)
    #expect(book.pages[0].visitID != book.pages[1].visitID)
  }

  @Test("A collectible lands on the open visit once")
  func collectOnce() {
    var book = PassportBook()
    book.arrive(in: "GB", at: start, catalogue: catalogue)
    let first = book.collect("big-ben", at: start + 60, source: .live, catalogue: catalogue)
    let second = book.collect("big-ben", at: start + 120, source: .live, catalogue: catalogue)
    #expect(first)
    #expect(!second)
    #expect(book.pages[0].items.map(\.collectibleID) == ["big-ben"])
  }

  @Test("Collecting with no open visit opens one (first launch)")
  func collectOpensPage() {
    var book = PassportBook()
    book.collect("tower-bridge", at: start, source: .live, catalogue: catalogue)
    #expect(book.pages.map(\.countryCode) == ["GB"])
  }

  @Test("A full page continues onto the next page of the same visit")
  func overflowContinues() {
    var book = PassportBook(pageCapacity: 2)
    book.arrive(in: "GB", at: start, catalogue: catalogue)
    for id in ["big-ben", "tower-bridge", "st-pauls"] {
      book.collect(id, at: start + 60, source: .live, catalogue: catalogue)
    }
    #expect(book.pages.count == 2)
    #expect(book.pages[1].continuationIndex == 1)
    #expect(book.pages[1].visitID == book.pages[0].visitID)
    #expect(book.pages[1].items.map(\.collectibleID) == ["st-pauls"])
  }

  @Test("SwiftData store round-trips the book")
  @MainActor
  func storeRoundTrip() throws {
    var book = PassportBook()
    book.arrive(in: "GB", at: start, catalogue: catalogue)
    book.collect("big-ben", at: start + 60, source: .live, catalogue: catalogue)
    book.collect("st-pauls", at: start + 90, source: .photo, catalogue: catalogue)
    book.depart(from: "GB", at: start + 3_600)
    book.arrive(in: "FR", at: start + 7_200, catalogue: catalogue)

    let container = try CollectionStore.makeContainer(inMemory: true)
    let store = CollectionStore(context: container.mainContext)
    try store.save(book)
    let loaded = try store.load()
    #expect(loaded == book)

    try store.deleteAll()
    #expect(try store.load().pages.isEmpty)
  }
}
