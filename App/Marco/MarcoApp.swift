// xcode: set sdk=iOS

import Collection
import SwiftData
import SwiftUI

@main
struct MarcoApp: App {
  private let container: ModelContainer

  init() {
    do {
      container = try CollectionStore.makeContainer()
    } catch {
      fatalError("Could not open the on-device store: \(error)")
    }
  }

  var body: some Scene {
    WindowGroup {
      RootView(store: CollectionStore(context: container.mainContext))
    }
    .modelContainer(container)
  }
}
