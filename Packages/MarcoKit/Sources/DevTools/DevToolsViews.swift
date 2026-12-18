#if DEBUG
  import Catalogue
  import LocationEngine
  import SwiftUI
  import UniformTypeIdentifiers

  /// The debug menu: location simulator, trip recorder, visit log and physics playground.
  /// Debug builds only.
  public struct DevToolsView: View {
    @State private var simulator: LocationSimulator
    private let recorder: TripRecorder
    private let catalogue: Catalogue
    private let onUseRealLocation: () -> Void

    public init(
      engine: LocationEngine,
      recorder: TripRecorder,
      catalogue: Catalogue,
      onUseRealLocation: @escaping () -> Void
    ) {
      _simulator = State(initialValue: LocationSimulator(engine: engine))
      self.recorder = recorder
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
          Section {
            if recorder.isRecording {
              LabeledContent("Recording", value: "\(recorder.fixesThisRecording) fixes")
              Button("Stop recording", role: .destructive) { recorder.stop() }
            } else {
              Button("Start recording") { recorder.start() }
            }
            NavigationLink("Recordings (\(recorder.recordings.count))") {
              RecordingsView(recorder: recorder, simulator: simulator)
            }
            if let error = recorder.lastError {
              Text(error).font(.caption).foregroundStyle(.red)
            }
          } header: {
            Text("Trip recorder")
          } footer: {
            Text(
              simulator.engine.isUsingRealLocation
                ? "Records real location fixes until you stop it."
                : "Only real location is recorded. Tap Use real location first."
            )
          }
          Section("Diagnostics") {
            NavigationLink("Visit log") { VisitLogView(engine: simulator.engine) }
            NavigationLink("Physics playground") { PhysicsPlaygroundView(catalogue: catalogue) }
          }
        }
        .navigationTitle("Dev tools")
      }
    }
  }

  /// Saved recordings: replay one through the simulator, or share its GPX copy.
  public struct RecordingsView: View {
    let recorder: TripRecorder
    let simulator: LocationSimulator
    @State private var replayError: String?

    public init(recorder: TripRecorder, simulator: LocationSimulator) {
      self.recorder = recorder
      self.simulator = simulator
    }

    public var body: some View {
      List {
        ForEach(recorder.recordings) { recording in
          VStack(alignment: .leading, spacing: 6) {
            Text(recording.name)
            HStack {
              Button("Replay", systemImage: "play.fill") { replay(recording) }
              Spacer()
              if FileManager.default.fileExists(atPath: recording.gpxURL.path(percentEncoded: false)) {
                ShareLink(item: recording.gpxURL) { Label("GPX", systemImage: "square.and.arrow.up") }
              }
            }
            .buttonStyle(.borderless)
            .font(.callout)
          }
        }
        .onDelete { offsets in
          let doomed = offsets.map { recorder.recordings[$0] }
          for recording in doomed { recorder.delete(recording) }
        }
      }
      .overlay {
        if recorder.recordings.isEmpty {
          ContentUnavailableView(
            "No recordings yet",
            systemImage: "record.circle",
            description: Text("Start recording, then go for a walk.")
          )
        }
      }
      .navigationTitle("Recordings")
      .alert("Couldn't replay", isPresented: .constant(replayError != nil)) {
        Button("OK") { replayError = nil }
      } message: {
        Text(replayError ?? "")
      }
    }

    private func replay(_ recording: TripRecorder.Recording) {
      do {
        let fixes = try recorder.fixes(in: recording)
        guard !fixes.isEmpty else {
          replayError = "This recording has no fixes."
          return
        }
        simulator.play(fixes, named: recording.name)
      } catch {
        replayError = error.localizedDescription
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
#endif
