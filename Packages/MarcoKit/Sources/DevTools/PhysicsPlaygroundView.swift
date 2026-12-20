#if DEBUG
  import Catalogue
  import PassportUI
  import SwiftUI

  /// A debug page to bring any number of collectibles onto one page and tune how it feels.
  /// When a setting feels right, copy the values from the settings sheet into ``PagePhysics``.
  public struct PhysicsPlaygroundView: View {
    let catalogue: Catalogue
    @State private var physics = PagePhysics.standard
    @State private var count = 10
    @State private var sideChoice = SideChoice.alternate
    @State private var nextSide = EntrySide.right
    @State private var showingSettings = false
    @State private var showsReadings = true
    @State private var selfTest: SelfTestState = .idle

    public init(catalogue: Catalogue) {
      self.catalogue = catalogue
    }

    enum SideChoice: String, CaseIterable {
      case alternate = "Alternate"
      case left = "Left"
      case right = "Right"
    }

    enum SelfTestState: Equatable {
      case idle
      case running(String)
      case finished(passed: Bool, summary: String)
    }

    public var body: some View {
      PageStageHost(physics: physics, showsReadings: showsReadings) { stage in
        playgroundControls(stage)
      }
      .navigationTitle("Physics playground")
      .toolbar {
        ToolbarItem {
          Button("Settings", systemImage: "slider.horizontal.3") { showingSettings = true }
        }
      }
      .sheet(isPresented: $showingSettings) {
        NavigationStack { settings }
          .presentationDetents([.medium, .large])
          .presentationBackgroundInteraction(.enabled(upThrough: .medium))
      }
    }

    private func playgroundControls(_ stage: PageStage) -> some View {
      VStack(spacing: 8) {
        if case .running(let step) = selfTest {
          Text(step).font(.footnote)
        } else if case .finished(let passed, let summary) = selfTest {
          Text(passed ? "Self-test PASS" : "Self-test FAIL").font(.headline)
            .foregroundStyle(passed ? .green : .red)
          Text(summary).font(.caption2.monospaced()).textSelection(.enabled)
        }
        HStack {
          Button("Drop \(count)", systemImage: "arrow.down.to.line") { drop(on: stage) }
            .buttonStyle(.borderedProminent)
          Button("Run self-test", systemImage: "checklist") { runSelfTest(on: stage) }
            .buttonStyle(.bordered)
        }
        .disabled(isRunningSelfTest)
      }
      .padding(12)
      .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
      .padding(.bottom, 24)
    }

    private var isRunningSelfTest: Bool {
      if case .running = selfTest { return true }
      return false
    }

    private func drop(on stage: PageStage) {
      let side: EntrySide
      switch sideChoice {
      case .left: side = .left
      case .right: side = .right
      case .alternate:
        side = nextSide
        nextSide = nextSide == .right ? .left : .right
      }
      stage.arrive(SelfTestItems.make(count: count, from: catalogue), from: side)
    }

    private func runSelfTest(on stage: PageStage) {
      selfTest = .running("Starting")
      Task {
        let report = await PageSelfTest.run(stage: stage, items: SelfTestItems.make(count: 30, from: catalogue)) {
          selfTest = .running($0)
        }
        print(report.consoleLine)
        selfTest = .finished(passed: report.passed, summary: SelfTestItems.summary(of: report))
      }
    }

    private var settings: some View {
      Form {
        Section("Items") {
          Stepper("Items: \(count)", value: $count, in: 1...30)
          Picker("Come in from", selection: $sideChoice) {
            ForEach(SideChoice.allCases, id: \.self) { Text($0.rawValue) }
          }
          Toggle("Show measurements", isOn: $showsReadings)
        }
        Section("Gravity and tilt") {
          slider("Gravity × real", $physics.gravityScale, 0...3)
          slider("Tilt strength", $physics.tiltGain, 0...6)
          slider("Shake strength", $physics.shakeGain, 0...4)
          slider("Toss strength (up and down)", $physics.tossGain, 0...4)
          slider("Seconds to settle at a new angle", $physics.settleTime, 0.5...8)
        }
        Section("Surface") {
          slider("Static friction", $physics.staticFriction, 0...1.5)
          slider("Sliding friction", $physics.dynamicFriction, 0...1.5)
          slider("Bounce", $physics.restitution, 0...1)
          slider("Slide damping", $physics.linearDamping, 0...3)
          slider("Spin damping", $physics.angularDamping, 0...3)
        }
        Section("Arrival") {
          slider("Delay after the turn (s)", $physics.entryDelay, 0...1)
          slider("Entry speed (m/s)", $physics.entrySpeed, 0...3)
          slider("Seconds between items", $physics.entryInterval, 0...0.3)
        }
        Section {
          Button("Back to standard") { physics = .standard }
          Text(summary)
            .font(.caption.monospaced())
            .textSelection(.enabled)
        } footer: {
          Text("Changes apply to items already on the page. Tap Drop to see the arrival again.")
        }
      }
      .navigationTitle("Physics")
    }

    private func slider<Value: BinaryFloatingPoint>(
      _ title: String,
      _ value: Binding<Value>,
      _ range: ClosedRange<Value>
    ) -> some View where Value.Stride: BinaryFloatingPoint {
      VStack(alignment: .leading, spacing: 2) {
        LabeledContent(title, value: Double(value.wrappedValue), format: .number.precision(.fractionLength(2)))
        Slider(value: value, in: range)
      }
    }

    /// The current values, ready to paste into ``PagePhysics``.
    private var summary: String {
      let values: [(String, Double)] = [
        ("gravityScale", Double(physics.gravityScale)),
        ("staticFriction", Double(physics.staticFriction)),
        ("dynamicFriction", Double(physics.dynamicFriction)),
        ("restitution", Double(physics.restitution)),
        ("linearDamping", Double(physics.linearDamping)),
        ("angularDamping", Double(physics.angularDamping)),
        ("tiltGain", physics.tiltGain),
        ("shakeGain", physics.shakeGain),
        ("tossGain", physics.tossGain),
        ("settleTime", physics.settleTime),
        ("entryDelay", physics.entryDelay),
        ("entrySpeed", Double(physics.entrySpeed)),
        ("entryInterval", physics.entryInterval),
      ]
      return values.map { "\($0.0) = \(String(format: "%.2f", $0.1))" }.joined(separator: "\n")
    }
  }
#endif
