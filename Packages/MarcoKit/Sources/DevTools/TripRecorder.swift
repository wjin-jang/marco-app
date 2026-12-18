#if DEBUG
  import Foundation
  import LocationEngine
  import Observation
  import os

  /// Records the real fixes the engine receives, so a day out can be replayed at the desk.
  /// Debug builds only. Recordings live in the app's Documents folder, under Recordings.
  @MainActor
  @Observable
  public final class TripRecorder {
    public struct Recording: Identifiable, Hashable, Sendable {
      /// The CSV file with every fix.
      public var url: URL
      /// The GPX copy, written when recording stops.
      public var gpxURL: URL { url.deletingPathExtension().appendingPathExtension("gpx") }
      public var name: String { url.deletingPathExtension().lastPathComponent }
      public var id: URL { url }
    }

    public private(set) var isRecording = false
    public private(set) var fixesThisRecording = 0
    public private(set) var recordings: [Recording] = []
    public private(set) var lastError: String?

    @ObservationIgnored private let folder: URL
    @ObservationIgnored private var current: (recording: Recording, handle: FileHandle)?
    @ObservationIgnored private let logger = Logger(subsystem: "app.marco", category: "TripRecorder")

    public init(folder: URL = URL.documentsDirectory.appending(path: "Recordings")) {
      self.folder = folder
      reload()
    }

    /// Starts listening to the engine. Only real Core Location fixes are recorded.
    public func attach(to engine: LocationEngine) {
      engine.onFix = { [weak self] fix, isLive in
        if isLive { self?.record(fix) }
      }
    }

    public func start() {
      guard !isRecording else { return }
      do {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let stamp = formatter.string(from: Date())
        let url = folder.appending(path: "Trip \(stamp).csv")
        try Data((TripRecording.header + "\n").utf8).write(to: url)
        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        current = (Recording(url: url), handle)
        fixesThisRecording = 0
        isRecording = true
        lastError = nil
        reload()
      } catch {
        fail("Couldn't start recording", error)
      }
    }

    public func stop() {
      guard let current else { return }
      try? current.handle.close()
      self.current = nil
      isRecording = false
      do {
        let points = try self.fixes(in: current.recording)
        try Data(TripRecording.gpx(from: points, name: current.recording.name).utf8)
          .write(to: current.recording.gpxURL, options: .atomic)
      } catch {
        fail("Couldn't write the GPX copy", error)
      }
      reload()
    }

    public func record(_ fix: LocationFix) {
      guard let current else { return }
      do {
        try current.handle.write(contentsOf: Data((TripRecording.line(for: fix) + "\n").utf8))
        fixesThisRecording += 1
      } catch {
        fail("Couldn't save a fix", error)
      }
    }

    public func fixes(in recording: Recording) throws -> [LocationFix] {
      TripRecording.fixes(fromCSV: try String(contentsOf: recording.url, encoding: .utf8))
    }

    public func delete(_ recording: Recording) {
      guard recording != current?.recording else { return }
      try? FileManager.default.removeItem(at: recording.url)
      try? FileManager.default.removeItem(at: recording.gpxURL)
      reload()
    }

    private func reload() {
      let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
      recordings = files.filter { $0.pathExtension == "csv" }
        .map { Recording(url: $0) }
        .sorted { $0.name > $1.name }
    }

    private func fail(_ message: String, _ error: any Error) {
      lastError = "\(message): \(error.localizedDescription)"
      logger.error("\(message, privacy: .public): \(error.localizedDescription, privacy: .public)")
    }
  }
#endif
