import Catalogue
import Collection
import LocationEngine
import Observation
import os

/// Wires the location engine to the passport: engine events become pages and collectibles.
@MainActor
@Observable
final class AppModel {
  let catalogue: Catalogue
  let engine: LocationEngine
  private(set) var book: PassportBook
  private let store: CollectionStore
  private let logger = Logger(subsystem: "app.marco", category: "AppModel")

  init(store: CollectionStore) {
    let catalogue: Catalogue
    do {
      catalogue = try Catalogue.bundled()
    } catch {
      fatalError("The bundled catalogue is missing or invalid: \(error)")
    }
    self.catalogue = catalogue
    self.store = store
    self.engine = LocationEngine(catalogue: catalogue)
    self.book = (try? store.load()) ?? PassportBook()
    engine.onEvent = { [weak self] event in self?.apply(event) }
  }

  func useRealLocation() {
    engine.start(CoreLocationSource())
  }

  private func apply(_ event: EngineEvent) {
    switch event {
    case .enteredCountry(let code, let date):
      book.arrive(in: code, at: date, catalogue: catalogue)
    case .leftCountry(let code, let date):
      book.depart(from: code, at: date)
    case .visitConfirmed(let id, let date):
      book.collect(id, at: date, source: .live, catalogue: catalogue)
    case .geofencesRefreshed, .regionEntered, .visitRejected:
      return
    }
    do {
      try store.save(book)
    } catch {
      logger.error("Saving the passport failed: \(error.localizedDescription)")
    }
  }
}
