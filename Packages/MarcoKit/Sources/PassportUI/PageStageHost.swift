import SwiftUI

/// Makes a ``PageStage`` for the space it is given, once, and shows it with `controls` along the
/// bottom. The stage keeps the shape it was made with, so nothing can rebuild it mid-swipe.
public struct PageStageHost<Controls: View>: View {
  public var physics: PagePhysics
  public var showsReadings: Bool
  private let controls: (PageStage) -> Controls
  @State private var stage: PageStage?

  public init(
    physics: PagePhysics = .standard,
    showsReadings: Bool = false,
    @ViewBuilder controls: @escaping (PageStage) -> Controls
  ) {
    self.physics = physics
    self.showsReadings = showsReadings
    self.controls = controls
  }

  public var body: some View {
    ZStack(alignment: .bottom) {
      if let stage {
        PageStageView(stage: stage, showsReadings: showsReadings)
        controls(stage)
      } else {
        Color(white: 0.95)
      }
    }
    .onGeometryChange(for: CGSize.self) {
      $0.size
    } action: { size in
      guard stage == nil, size.width > 0, size.height > 0 else { return }
      stage = PageStage(page: PageStage.pageSize(aspect: Float(size.width / size.height)), physics: physics)
    }
    .onChange(of: physics) { stage?.apply(physics) }
  }
}
