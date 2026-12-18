import Catalogue
import LocationEngine
import SwiftUI
import UniformTypeIdentifiers

/// The debug menu: location simulator and visit log. Debug builds only.
public struct DevToolsView: View {
  @State private var simulator: LocationSimulator
  private let catalogue: Catalogue
  private let onUseRealLocation: () -> Void

  public init(engine: LocationEngine, catalogue: Catalogue, onUseRealLocation: @escaping () -> Void) {
    _simulator = State(initialValue: LocationSimulator(engine: engine))
    self.catalogue = catalogue
    self.onUseRealLocation = onUseRealLocation
  }

  public var body: some View {
    NavigationStack {
      List {
        Section("Location simulator") {
          NavigationLink("Trips and teleports") {
            LocationSimulatorView(simulator: simulator, catalogue: catalogue)
          }
          Button("Use real location", action: onUseRealLocation)
        }
        Section("Diagnostics") {
          NavigationLink("Visit log") { VisitLogView(engine: simulator.engine) }
        }
      }
      .navigationTitle("Dev tools")
    }
  }
}

public struct LocationSimulatorView: View {
  @Bindable var simulator: LocationSimulator
  let catalogue: Catalogue
  @State private var importingGPX = false
  @State private var importError: String?

  public init(simulator: LocationSimulator, catalogue: Catalogue) {
    self.simulator = simulator
    self.catalogue = catalogue
  }

  public var body: some View {
    List {
      Section("Status") {
        LabeledContent("Country", value: simulator.engine.currentCountry ?? "None")
        if let fix = simulator.engine.lastFix {
          LabeledContent(
            "Last fix",
            value: String(format: "%.4f, %.4f", fix.coordinate.latitude, fix.coordinate.longitude)
          )
        }
        if let name = simulator.nowPlaying, simulator.engine.isRunning {
          LabeledContent("Playing", value: name)
          Button("Stop", role: .destructive) { simulator.stop() }
        }
      }
      Section("Speed") {
        Picker("Simulated seconds per second", selection: $simulator.speed) {
          Text("1×").tag(1.0)
          Text("60×").tag(60.0)
          Text("600×").tag(600.0)
        }
        .pickerStyle(.segmented)
      }
      Section("Scripted trips") {
        ForEach(SimulatedTrip.builtIn) { trip in
          Button(trip.name) { simulator.play(trip) }
        }
        Button("Replay a GPX file…") { importingGPX = true }
      }
      Section("Teleport to a collectible") {
        ForEach(catalogue.collectibles) { item in
          Button(item.name) { simulator.teleport(to: item) }
        }
      }
    }
    .navigationTitle("Location simulator")
    .fileImporter(isPresented: $importingGPX, allowedContentTypes: [UTType(filenameExtension: "gpx") ?? .xml]) {
      result in
      do {
        let url = try result.get()
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        try simulator.playGPX(Data(contentsOf: url), named: url.lastPathComponent)
      } catch {
        importError = error.localizedDescription
      }
    }
    .alert("Couldn't read GPX", isPresented: .constant(importError != nil)) {
      Button("OK") { importError = nil }
    } message: {
      Text(importError ?? "")
    }
  }
}

/// Every engine event and why a visit did or did not count.
public struct VisitLogView: View {
  let engine: LocationEngine

  public init(engine: LocationEngine) {
    self.engine = engine
  }

  public var body: some View {
    List(engine.log.reversed()) { entry in
      VStack(alignment: .leading, spacing: 2) {
        Text(entry.message)
        Text(entry.event.date.formatted(date: .abbreviated, time: .standard))
          .font(.caption)
          .foregroundStyle(.secondary)
      }
    }
    .overlay {
      if engine.log.isEmpty {
        ContentUnavailableView("No events yet", systemImage: "location.slash", description: Text("Play a trip."))
      }
    }
    .navigationTitle("Visit log")
    .toolbar {
      Button("Clear") { engine.clearLog() }
    }
  }
}
