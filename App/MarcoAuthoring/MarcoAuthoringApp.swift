import SwiftUI

/// Woojin's tool for placing handmade collectibles and writing the catalogue into the repo.
@main
struct MarcoAuthoringApp: App {
  @State private var document = CatalogueDocument()

  var body: some Scene {
    WindowGroup("Marco Authoring") {
      AuthoringView(document: document)
        .frame(minWidth: 1_000, minHeight: 640)
    }
    .commands {
      CommandGroup(replacing: .saveItem) {
        Button("Save Catalogue") { document.save() }
          .keyboardShortcut("s")
      }
    }
  }
}
