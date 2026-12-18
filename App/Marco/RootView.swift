import Collection
import PassportUI
import SwiftUI

#if DEBUG
  import DevTools
#endif

struct RootView: View {
  @State private var model: AppModel
  @State private var showingDevTools = false

  init(store: CollectionStore) {
    _model = State(initialValue: AppModel(store: store))
  }

  var body: some View {
    PassportView(book: model.book, catalogue: model.catalogue)
      .task { model.useRealLocation() }
      #if DEBUG
        .overlay(alignment: .bottomTrailing) {
          Button {
            showingDevTools = true
          } label: {
            Image(systemName: "ladybug")
            .padding(12)
            .background(.thinMaterial, in: Circle())
          }
          .padding()
          .accessibilityLabel("Dev tools")
        }
        .sheet(isPresented: $showingDevTools) {
          DevToolsView(engine: model.engine, catalogue: model.catalogue) {
            model.useRealLocation()
            showingDevTools = false
          }
        }
      #endif
  }
}
