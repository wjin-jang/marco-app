import Catalogue
import MapKit
import PassportUI
import SwiftUI

struct AuthoringView: View {
  @Bindable var document: CatalogueDocument
  @State private var selection: String?
  @State private var showingIssues = false

  var body: some View {
    NavigationSplitView {
      List(selection: $selection) {
        ForEach(document.catalogue.cities) { city in
          Section(city.name) {
            ForEach(document.catalogue.collectibles.filter { $0.cityID == city.id }) { item in
              Label(item.name, systemImage: symbol(for: item.kind)).tag(item.id)
            }
          }
        }
      }
      .navigationSplitViewColumnWidth(min: 220, ideal: 260)
      .toolbar {
        Button("Add", systemImage: "plus") { selection = document.addCollectible() }
      }
    } detail: {
      if let id = selection, let item = document.catalogue.collectible(id: id) {
        CollectibleEditor(collectible: item, cities: document.catalogue.cities) { document.update($0) }
          .id(id)
      } else {
        ContentUnavailableView("Pick a collectible", systemImage: "mappin.and.ellipse")
      }
    }
    .navigationSubtitle(document.fileURL?.lastPathComponent ?? "No catalogue")
    .toolbar {
      ToolbarItemGroup(placement: .primaryAction) {
        Button {
          showingIssues = true
        } label: {
          let errors = document.issues.filter { $0.severity == .error }.count
          Label(errors == 0 ? "Valid" : "\(errors) errors", systemImage: errors == 0 ? "checkmark.seal" : "xmark.seal")
        }
        .popover(isPresented: $showingIssues) { IssuesList(issues: document.issues) }
        Button("Save", systemImage: "square.and.arrow.down") { document.save() }
          .disabled(!document.hasUnsavedChanges)
      }
    }
    .alert("Catalogue", isPresented: .constant(document.lastError != nil)) {
      Button("OK") { document.lastError = nil }
    } message: {
      Text(document.lastError ?? "")
    }
  }

  private func symbol(for kind: CollectibleKind) -> String {
    switch kind {
    case .pin: "pin"
    case .badge: "shield"
    case .miniature: "building.columns"
    case .sticker: "note"
    }
  }
}

struct IssuesList: View {
  var issues: [ValidationIssue]

  var body: some View {
    List(issues, id: \.self) { issue in
      Label(issue.description, systemImage: issue.severity == .error ? "xmark.octagon" : "exclamationmark.triangle")
        .foregroundStyle(issue.severity == .error ? .red : .secondary)
    }
    .frame(width: 460, height: 300)
    .overlay {
      if issues.isEmpty { Text("No issues") }
    }
  }
}

/// Edits one collectible: details on the left, map and physics preview on the right.
struct CollectibleEditor: View {
  @State var collectible: Collectible
  var cities: [City]
  var onChange: (Collectible) -> Void

  var body: some View {
    HSplitView {
      Form {
        TextField("ID", text: $collectible.id).disabled(true)
        TextField("Name", text: $collectible.name)
        Picker("Type", selection: $collectible.kind) {
          ForEach(CollectibleKind.allCases, id: \.self) { Text($0.rawValue.capitalized) }
        }
        Picker("Rarity", selection: $collectible.rarity) {
          ForEach(Rarity.allCases, id: \.self) { Text($0.rawValue.capitalized) }
        }
        Picker("Launch city", selection: $collectible.cityID) {
          ForEach(cities) { Text($0.name).tag($0.id) }
        }
        LabeledContent("Radius") {
          Slider(value: $collectible.radiusMeters, in: 15...1_000, step: 5)
          Text("\(Int(collectible.radiusMeters)) m").monospacedDigit().frame(width: 60, alignment: .trailing)
        }
        Picker("Placeholder", selection: $collectible.model.placeholder) {
          ForEach(PlaceholderShape.allCases, id: \.self) { Text($0.rawValue.capitalized) }
        }
        LabeledContent("Handmade model", value: collectible.model.usdzFile ?? "Not imported yet")
        TextField("Description", text: $collectible.summary, axis: .vertical)
          .lineLimit(3...6)
        LabeledContent(
          "Location",
          value: String(format: "%.5f, %.5f", collectible.center.latitude, collectible.center.longitude)
        )
      }
      .formStyle(.grouped)
      .frame(minWidth: 320)

      VSplitView {
        PlacementMap(collectible: $collectible)
          .frame(minHeight: 280)
        PageSceneView(collectibles: [collectible])
          .frame(minHeight: 240)
      }
    }
    .onChange(of: collectible) { _, new in onChange(new) }
  }
}

/// Click the map to move the collection point; the circle shows the radius.
struct PlacementMap: View {
  @Binding var collectible: Collectible
  @State private var position: MapCameraPosition = .automatic

  var body: some View {
    MapReader { proxy in
      Map(position: $position) {
        Marker(collectible.name, coordinate: clCoordinate)
        MapCircle(center: clCoordinate, radius: collectible.radiusMeters)
          .foregroundStyle(.red.opacity(0.2))
          .stroke(.red, lineWidth: 1)
      }
      .onTapGesture { point in
        guard let coordinate = proxy.convert(point, from: .local) else { return }
        collectible.center = Coordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)
      }
    }
    .onAppear {
      position = .region(
        MKCoordinateRegion(center: clCoordinate, latitudinalMeters: 1_500, longitudinalMeters: 1_500)
      )
    }
  }

  private var clCoordinate: CLLocationCoordinate2D {
    CLLocationCoordinate2D(latitude: collectible.center.latitude, longitude: collectible.center.longitude)
  }
}
