import Collection
import PassportUI
import SwiftUI

#if DEBUG
  import DevTools
#endif

struct RootView: View {
  @State private var model: AppModel
  @State private var showingDevTools = false
  #if DEBUG
    /// Lives as long as the app, so a recording carries on with the dev tools closed.
    @State private var recorder = TripRecorder()
  #endif

  init(store: CollectionStore) {
    _model = State(initialValue: AppModel(store: store))
  }

  var body: some View {
    #if DEBUG
      if SelfTestScreen.isRequested {
        SelfTestScreen(catalogue: model.catalogue)
      } else {
        passport
      }
    #else
      passport
    #endif
  }

  private var passport: some View {
    PassportView(book: model.book, catalogue: model.catalogue)
      .task {
        #if DEBUG
          recorder.attach(to: model.engine)
        #endif
        model.useRealLocation()
      }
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
          DevToolsView(engine: model.engine, recorder: recorder, catalogue: model.catalogue) {
            model.useRealLocation()
            showingDevTools = false
          }
        }
      #endif
  }
}
