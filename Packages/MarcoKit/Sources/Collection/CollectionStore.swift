import Foundation
import SwiftData

/// SwiftData record for one passport page. Lives on device only.
@Model
public final class PageRecord {
  @Attribute(.unique) public var id: UUID
  public var visitID: UUID
  public var countryCode: String
  public var arrival: Date
  public var departure: Date?
  public var continuationIndex: Int
  @Relationship(deleteRule: .cascade, inverse: \ItemRecord.page) public var items: [ItemRecord] = []

  public init(_ page: VisitPage) {
    id = page.id
    visitID = page.visitID
    countryCode = page.countryCode
    arrival = page.arrival
    departure = page.departure
    continuationIndex = page.continuationIndex
  }
}

@Model
public final class ItemRecord {
  public var collectibleID: String
  public var collectedAt: Date
  public var sourceRaw: String
  /// Position in the page's item list.
  public var order: Int
  public var page: PageRecord?

  public init(_ item: CollectedItem, order: Int) {
    collectibleID = item.collectibleID
    collectedAt = item.collectedAt
    sourceRaw = item.source.rawValue
    self.order = order
  }
}

/// Loads and saves a ``PassportBook`` in SwiftData.
@MainActor
public struct CollectionStore {
  public static let modelTypes: [any PersistentModel.Type] = [PageRecord.self, ItemRecord.self]

  public let context: ModelContext

  public init(context: ModelContext) {
    self.context = context
  }

  public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
    let schema = Schema(modelTypes)
    let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
    return try ModelContainer(for: schema, configurations: [configuration])
  }

  public func load() throws -> PassportBook {
    let records = try context.fetch(FetchDescriptor<PageRecord>())
    let pages = records.map { record in
      VisitPage(
        id: record.id,
        visitID: record.visitID,
        countryCode: record.countryCode,
        arrival: record.arrival,
        departure: record.departure,
        continuationIndex: record.continuationIndex,
        items: record.items.sorted { $0.order < $1.order }.map {
          CollectedItem(
            collectibleID: $0.collectibleID,
            collectedAt: $0.collectedAt,
            source: FindSource(rawValue: $0.sourceRaw) ?? .live
          )
        }
      )
    }
    return PassportBook(pages: pages)
  }

  /// Replaces what is stored with `book`. Fine at passport scale (tens of pages).
  public func save(_ book: PassportBook) throws {
    try context.delete(model: PageRecord.self)
    for page in book.pages {
      let record = PageRecord(page)
      context.insert(record)
      record.items = page.items.enumerated().map { ItemRecord($1, order: $0) }
    }
    try context.save()
  }

  /// "Delete everything" from the privacy controls.
  public func deleteAll() throws {
    try context.delete(model: PageRecord.self)
    try context.delete(model: ItemRecord.self)
    try context.save()
  }
}
