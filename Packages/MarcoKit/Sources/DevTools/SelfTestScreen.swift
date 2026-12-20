#if DEBUG
  import Catalogue
  import Foundation
  import PassportUI
  import SwiftUI

  /// Collectibles for the playground and the self-test: the catalogue's items, repeated as needed.
  enum SelfTestItems {
    static func make(count: Int, from catalogue: Catalogue) -> [Collectible] {
      let all = catalogue.collectibles
      guard !all.isEmpty else { return [] }
      return (0..<count).map { all[$0 % all.count] }
    }

    /// One short line per round, for the screen.
    static func summary(of report: PageSelfTest.Report) -> String {
      report.rounds.map { round in
        let drift = round.afterRest.restingDriftMillimetres.map { String(format: "%.2f mm", $0) } ?? "n/a"
        let arrival = round.afterArrival.arrivalSeconds.map { String(format: "%.2f s", $0) } ?? "n/a"
        let verdict = round.passed ? "ok" : round.failures.joined(separator: "; ")
        let fps = String(format: "%.0f fps", round.afterRest.framesPerSecond)
        return "\(round.number) \(round.side.rawValue): arrival \(arrival), drift \(drift), \(fps), "
          + "escapes \(round.afterRest.escapes): \(verdict)"
      }
      .joined(separator: "\n")
    }
  }

  /// Runs the page self-test as soon as the app opens. Started with the launch argument
  /// `-MarcoSelfTest YES`, which is how the simulator check runs it; `-MarcoSelfTestExit YES` also
  /// quits the app when it finishes, with exit code 0 for a pass and 1 for a fail.
  public struct SelfTestScreen: View {
    let catalogue: Catalogue
    @State private var status = "Starting"
    @State private var started = false

    public init(catalogue: Catalogue) {
      self.catalogue = catalogue
    }

    /// True when the app was launched to run the self-test.
    public static var isRequested: Bool {
      UserDefaults.standard.bool(forKey: "MarcoSelfTest")
    }

    public var body: some View {
      PageStageHost(showsReadings: true) { stage in
        Text(status)
          .font(.caption.monospaced())
          .padding(12)
          .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
          .padding(.bottom, 24)
          .task {
            guard !started else { return }
            started = true
            await run(on: stage)
          }
      }
    }

    private func run(on stage: PageStage) async {
      let report = await PageSelfTest.run(stage: stage, items: SelfTestItems.make(count: 30, from: catalogue)) {
        status = $0
      }
      print(report.consoleLine)
      status = (report.passed ? "PASS\n" : "FAIL\n") + SelfTestItems.summary(of: report)
      if UserDefaults.standard.bool(forKey: "MarcoSelfTestExit") {
        exit(report.passed ? 0 : 1)
      }
    }
  }
#endif
