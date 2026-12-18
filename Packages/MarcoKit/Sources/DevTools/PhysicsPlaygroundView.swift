#if DEBUG
  import Catalogue
  import PassportUI
  import SwiftUI

  /// A debug page to drop any set of collectibles and tune gravity, friction and bounce live.
  /// When a setting feels right, copy the values from the settings sheet into ``PagePhysics``.
  public struct PhysicsPlaygroundView: View {
    let catalogue: Catalogue
    @State private var physics = PagePhysics.standard
    @State private var chosen: Set<String>
    @State private var copies = 1
    @State private var round = 0
    @State private var showingSettings = false

    public init(catalogue: Catalogue) {
      self.catalogue = catalogue
      _chosen = State(initialValue: Set(catalogue.collectibles.map(\.id)))
    }

    /// The chosen collectibles, each repeated `copies` times with a unique ID.
    private var items: [Collectible] {
      catalogue.collectibles.filter { chosen.contains($0.id) }.flatMap { item in
        (0..<copies).map { copy in
          var instance = item
          if copy > 0 { instance.id = "\(item.id)#\(copy)" }
          return instance
        }
      }
    }

    public var body: some View {
      PageSceneView(collectibles: items, physics: physics)
        .id(round)
        .overlay(alignment: .top) {
          Text("\(items.count) items")
            .font(.caption.monospacedDigit())
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.thinMaterial, in: Capsule())
            .padding(.top, 8)
        }
        .navigationTitle("Physics playground")
        .toolbar {
          ToolbarItemGroup {
            Button("Drop again", systemImage: "arrow.counterclockwise") { round += 1 }
            Button("Settings", systemImage: "slider.horizontal.3") { showingSettings = true }
          }
        }
        .sheet(isPresented: $showingSettings) {
          NavigationStack { settings }
            .presentationDetents([.medium, .large])
            .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
    }

    private var settings: some View {
      Form {
        Section("Items") {
          Stepper("Copies of each: \(copies)", value: $copies, in: 1...10)
          ForEach(catalogue.collectibles) { item in
            Toggle(item.name, isOn: binding(for: item.id))
          }
        }
        Section("Gravity and tilt") {
          slider("Gravity × real", $physics.gravityScale, 0...3)
          slider("Tilt strength", $physics.tiltGain, 0...6)
          slider("Shake strength", $physics.shakeGain, 0...4)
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
          slider("Entry speed (m/s)", $physics.entrySpeed, 0...3)
          slider("Seconds between items", $physics.entryInterval, 0...0.5)
        }
        Section {
          Button("Back to standard") { physics = .standard }
          Text(summary)
            .font(.caption.monospaced())
            .textSelection(.enabled)
        } footer: {
          Text("Changes apply to items already on the page. Tap Drop again to see the arrival.")
        }
      }
      .navigationTitle("Physics")
    }

    private func binding(for id: String) -> Binding<Bool> {
      Binding(
        get: { chosen.contains(id) },
        set: { isOn in
          if isOn { chosen.insert(id) } else { chosen.remove(id) }
        }
      )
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
        ("settleTime", physics.settleTime),
        ("entrySpeed", Double(physics.entrySpeed)),
        ("entryInterval", physics.entryInterval),
      ]
      return values.map { "\($0.0) = \(String(format: "%.2f", $0.1))" }.joined(separator: "\n")
    }
  }
#endif
