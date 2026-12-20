import RealityKit
import SwiftUI

/// Shows a ``PageStage``. The 3D view is made once and never rebuilt: everything that changes on
/// the page is done through the stage, not by SwiftUI.
public struct PageStageView: View {
  public let stage: PageStage
  /// Shows the page's own measurements in a corner, for testing.
  public var showsReadings: Bool

  public init(stage: PageStage, showsReadings: Bool = false) {
    self.stage = stage
    self.showsReadings = showsReadings
  }

  public var body: some View {
    RealityView { content in
      content.camera = .virtual
      content.add(stage.root)
      let stage = stage
      stage.frameUpdates = content.subscribe(to: SceneEvents.Update.self) { event in
        let deltaTime = Float(event.deltaTime)
        MainActor.assumeIsolated { stage.tick(deltaTime: deltaTime) }
      }
    }
    .background(Color(white: 0.95))
    .overlay(alignment: .topLeading) {
      if showsReadings { PageReadingsOverlay(metrics: stage.metrics) }
    }
    .onAppear { stage.start() }
    .onDisappear { stage.stop() }
  }
}

/// The page's measurements, a few times a second. Its own view, so the 3D view above never
/// redraws when the numbers change.
struct PageReadingsOverlay: View {
  let metrics: PageMetrics

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      ForEach(metrics.reading.lines, id: \.self) { Text($0) }
    }
    .font(.caption2.monospacedDigit())
    .padding(8)
    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
    .padding(.top, 60)
    .padding(.leading, 12)
    .allowsHitTesting(false)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("page-readings")
  }
}
