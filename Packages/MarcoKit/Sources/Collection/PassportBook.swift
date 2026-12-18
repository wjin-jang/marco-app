import Catalogue
import Foundation

public enum FindSource: String, Codable, Hashable, Sendable {
  case live
  case photo
}

public struct CollectedItem: Codable, Hashable, Sendable {
  public var collectibleID: String
  public var collectedAt: Date
  /// Recorded for the visit log only: photo finds look and behave exactly like live ones.
  public var source: FindSource

  public init(collectibleID: String, collectedAt: Date, source: FindSource) {
    self.collectibleID = collectibleID
    self.collectedAt = collectedAt
    self.source = source
  }
}

/// One page of the passport. A visit with more items than fit continues on further pages
/// that share its `visitID`.
public struct VisitPage: Codable, Hashable, Sendable, Identifiable {
  public var id: UUID
  public var visitID: UUID
  public var countryCode: String
  public var arrival: Date
  public var departure: Date?
  /// 0 for the visit's first page, 1 for its first continuation, and so on.
  public var continuationIndex: Int
  public var items: [CollectedItem]

  public init(
    id: UUID = UUID(),
    visitID: UUID,
    countryCode: String,
    arrival: Date,
    departure: Date? = nil,
    continuationIndex: Int = 0,
    items: [CollectedItem] = []
  ) {
    self.id = id
    self.visitID = visitID
    self.countryCode = countryCode
    self.arrival = arrival
    self.departure = departure
    self.continuationIndex = continuationIndex
    self.items = items
  }
}

/// Turns confirmed visits and border crossings into passport pages. Pure value logic;
/// ``CollectionStore`` persists it with SwiftData.
public struct PassportBook: Codable, Hashable, Sendable {
  public private(set) var pages: [VisitPage]
  /// Live physics bodies per page before a visit continues onto a new page.
  public var pageCapacity: Int

  public init(pages: [VisitPage] = [], pageCapacity: Int = 30) {
    self.pages = pages.sorted { ($0.arrival, $0.continuationIndex) < ($1.arrival, $1.continuationIndex) }
    self.pageCapacity = pageCapacity
  }

  /// Every page of the visit that is still open in `countryCode`, if any.
  private func openVisit(in countryCode: String) -> UUID? {
    pages.last { $0.countryCode == countryCode && $0.departure == nil }?.visitID
  }

  /// Opens a new visit page. Countries not in `catalogue` are ignored until added.
  /// Every arrival, including a return to the same country, starts a new visit.
  public mutating func arrive(in countryCode: String, at date: Date, catalogue: Catalogue) {
    guard catalogue.country(code: countryCode) != nil, openVisit(in: countryCode) == nil else { return }
    pages.append(VisitPage(visitID: UUID(), countryCode: countryCode, arrival: date))
  }

  /// Presses the departure date onto every page of the open visit.
  public mutating func depart(from countryCode: String, at date: Date) {
    guard let visit = openVisit(in: countryCode) else { return }
    for index in pages.indices where pages[index].visitID == visit {
      pages[index].departure = date
    }
  }

  /// Adds a collectible to the latest visit in its country, opening one if needed.
  /// A collectible is only added once per visit.
  @discardableResult
  public mutating func collect(
    _ collectibleID: String,
    at date: Date,
    source: FindSource,
    catalogue: Catalogue
  ) -> Bool {
    guard
      let item = catalogue.collectible(id: collectibleID),
      let countryCode = catalogue.city(id: item.cityID)?.countryCode,
      catalogue.country(code: countryCode) != nil
    else { return false }

    let visit: UUID
    if let open = openVisit(in: countryCode) {
      visit = open
    } else if let latest = pages.last(where: { $0.countryCode == countryCode }), source == .photo {
      // Old photos land on the most recent visit to that country.
      visit = latest.visitID
    } else {
      arrive(in: countryCode, at: date, catalogue: catalogue)
      guard let opened = openVisit(in: countryCode) else { return false }
      visit = opened
    }

    let visitPages = pages.indices.filter { pages[$0].visitID == visit }
    if visitPages.contains(where: { pages[$0].items.contains { $0.collectibleID == collectibleID } }) {
      return false
    }
    let newItem = CollectedItem(collectibleID: collectibleID, collectedAt: date, source: source)
    if let last = visitPages.last, pages[last].items.count < pageCapacity {
      pages[last].items.append(newItem)
    } else if let last = visitPages.last {
      let template = pages[last]
      let continuation = VisitPage(
        visitID: visit,
        countryCode: template.countryCode,
        arrival: template.arrival,
        departure: template.departure,
        continuationIndex: template.continuationIndex + 1,
        items: [newItem]
      )
      pages.insert(continuation, at: last + 1)
    }
    return true
  }

  /// Traveller stats for the ID page.
  public var stats: Stats {
    let items = pages.flatMap(\.items)
    return Stats(
      countries: Set(pages.map(\.countryCode)).count,
      collectibles: Set(items.map(\.collectibleID)).count,
      firstTrip: pages.first?.arrival,
      latestTrip: pages.last?.arrival
    )
  }

  public struct Stats: Hashable, Sendable {
    public var countries: Int
    public var collectibles: Int
    public var firstTrip: Date?
    public var latestTrip: Date?
  }
}
