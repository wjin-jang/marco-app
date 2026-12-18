import Catalogue
import Foundation
import Observation

/// The catalogue being edited, read from and written back to the repo.
@MainActor
@Observable
final class CatalogueDocument {
  /// The catalogue JSON in this checkout, found from this source file's path at build time.
  /// A dev tool convenience: Marco Authoring is only ever run from Xcode on Woojin's Mac.
  static let repoCatalogueURL = URL(filePath: #filePath)
    .deletingLastPathComponent()
    .appending(path: "../../Packages/MarcoKit/Sources/Catalogue/Resources/catalogue.json")
    .standardized

  var catalogue = Catalogue()
  var fileURL: URL?
  var issues: [ValidationIssue] = []
  var lastError: String?
  var hasUnsavedChanges = false

  init() {
    open(Self.repoCatalogueURL)
  }

  func open(_ url: URL) {
    do {
      catalogue = try Catalogue.load(from: url)
      fileURL = url
      hasUnsavedChanges = false
      validate()
    } catch {
      lastError = "Couldn't open \(url.path): \(error.localizedDescription)"
    }
  }

  func save() {
    guard let fileURL else { return }
    validate()
    do {
      try catalogue.write(to: fileURL)
      hasUnsavedChanges = false
    } catch {
      lastError = "Couldn't save: \(error.localizedDescription)"
    }
  }

  func validate() {
    issues = CatalogueValidator().validate(catalogue)
  }

  func update(_ collectible: Collectible) {
    guard let index = catalogue.collectibles.firstIndex(where: { $0.id == collectible.id }) else { return }
    catalogue.collectibles[index] = collectible
    hasUnsavedChanges = true
    validate()
  }

  /// Adds a new collectible at the first city's centre and returns its id.
  func addCollectible() -> String {
    let city = catalogue.cities.first
    var number = catalogue.collectibles.count + 1
    while catalogue.collectible(id: "new-collectible-\(number)") != nil { number += 1 }
    let item = Collectible(
      id: "new-collectible-\(number)",
      name: "New collectible",
      kind: .pin,
      center: city?.center ?? Coordinate(latitude: 51.5074, longitude: -0.1278),
      radiusMeters: 100,
      summary: "",
      rarity: .common,
      cityID: city?.id ?? "",
      model: ModelReference(placeholder: .box)
    )
    catalogue.collectibles.append(item)
    hasUnsavedChanges = true
    validate()
    return item.id
  }

  func delete(id: String) {
    catalogue.collectibles.removeAll { $0.id == id }
    hasUnsavedChanges = true
    validate()
  }
}
