import Catalogue
import Foundation

/// A scripted check of a page that runs the same way in the simulator and on the phone.
///
/// Each round brings items in from alternating sides, checks they all land on the page in time,
/// shakes and tilts the page with injected tilt, then holds still and measures resting drift.
/// The result is judged against the plan's pass marks and printed as one line of JSON so a script
/// can read it from the console.
@MainActor
public enum PageSelfTest {
  /// The pass marks from the prototype plan.
  public enum PassMark {
    public static let arrivalSeconds: Double = 2.5
    public static let restingDriftMillimetres: Double = 1
    public static let droppedFramesPerSecond: Double = 1
  }

  public struct Round: Sendable, Codable, Equatable {
    public var number: Int
    public var side: EntrySide
    public var afterArrival: PageReading
    public var afterShaking: PageReading
    public var afterRest: PageReading
    public var failures: [String]

    public var passed: Bool { failures.isEmpty }
  }

  public struct Report: Sendable, Codable, Equatable {
    public var items: Int
    public var judgesFrameRate: Bool
    public var rounds: [Round]
    public var passed: Bool { rounds.allSatisfy(\.passed) }

    /// The single console line a script looks for.
    public var consoleLine: String {
      let encoder = JSONEncoder()
      encoder.outputFormatting = [.sortedKeys]
      let json = (try? encoder.encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
      return "MARCO-SELFTEST \(passed ? "PASS" : "FAIL") \(json)"
    }
  }

  /// A step of injected motion, in multiples of gravity (x right, y up, z down the screen), held
  /// for `seconds`.
  struct TiltStep {
    var push: SIMD3<Float>
    var seconds: Double
  }

  /// Tilts each way, a hard shake back and forth, then hard tosses into the air.
  static let shaking: [TiltStep] =
    [
      TiltStep(push: [1, 0, 0], seconds: 1), TiltStep(push: [-1, 0, 0], seconds: 1),
      TiltStep(push: [0, 0, 1], seconds: 1), TiltStep(push: [0, 0, -1], seconds: 1),
    ] + (0..<10).map { TiltStep(push: [$0.isMultiple(of: 2) ? 3 : -3, 0, 0.4], seconds: 0.1) }
    + (0..<6).map { TiltStep(push: [0, $0.isMultiple(of: 2) ? 3 : -1, 0], seconds: 0.15) }

  /// Whether dropped frames count against a round. The simulator on a cloud Mac renders without
  /// a graphics card, so its frame rate says nothing about the phone's.
  public static var judgesFrameRate: Bool {
    #if targetEnvironment(simulator)
      false
    #else
      true
    #endif
  }

  /// Runs `rounds` rounds of `items` on `stage`, reporting progress as it goes.
  ///
  /// Waits are measured in page time (rendered frame time), so a slow simulator runs the same
  /// script as the phone, just more slowly.
  public static func run(
    stage: PageStage,
    items: [Collectible],
    rounds: Int = 3,
    progress: (String) -> Void = { _ in }
  ) async -> Report {
    var report = Report(items: items.count, judgesFrameRate: judgesFrameRate, rounds: [])
    progress("Waiting for the page to render steadily")
    await warmUp(stage: stage)
    for number in 1...max(rounds, 1) {
      let side: EntrySide = number.isMultiple(of: 2) ? .left : .right
      progress("Round \(number) of \(rounds): arriving from the \(side.rawValue)")
      let round = await runRound(number: number, side: side, stage: stage, items: items, progress: progress)
      report.rounds.append(judged(round, frameRate: judgesFrameRate))
    }
    stage.motion.injectedPush = nil
    return report
  }

  private static func runRound(
    number: Int,
    side: EntrySide,
    stage: PageStage,
    items: [Collectible],
    progress: (String) -> Void
  ) async -> Round {
    stage.motion.injectedPush = .zero
    stage.arrive(items, from: side)
    let afterArrival = await waitUntil(seconds: PassMark.arrivalSeconds + 1, stage: stage) { $0.isSettledOnPage }

    progress("Round \(number): tilting and shaking")
    for step in shaking {
      stage.motion.injectedPush = step.push * TiltGravity.g
      await pause(step.seconds, stage: stage)
    }
    stage.motion.injectedPush = .zero
    let afterShaking = stage.currentReading()

    progress("Round \(number): holding still")
    let windows = afterShaking.driftWindows
    // Two windows: the first lets anything still rolling from the shake come to rest.
    let afterRest = await waitUntil(seconds: 12, stage: stage) { $0.driftWindows >= windows + 2 }

    return Round(
      number: number, side: side, afterArrival: afterArrival, afterShaking: afterShaking, afterRest: afterRest,
      failures: [])
  }

  /// Applies the pass marks to a round.
  static func judged(_ round: Round, frameRate: Bool = true) -> Round {
    var failures: [String] = []
    let arrival = round.afterArrival
    if !arrival.isSettledOnPage { failures.append("not every item reached the page") }
    if let seconds = arrival.arrivalSeconds, seconds > PassMark.arrivalSeconds {
      failures.append(String(format: "arrival took %.2f s", seconds))
    }
    if arrival.seenAppearing > 0 { failures.append("\(arrival.seenAppearing) items seen appearing") }
    if arrival.wrongSide > 0 { failures.append("\(arrival.wrongSide) items from the wrong side") }
    if round.afterRest.offPage > 0 || round.afterShaking.offPage > 0 { failures.append("items left the page") }
    if let drift = round.afterRest.restingDriftMillimetres {
      if drift > PassMark.restingDriftMillimetres { failures.append(String(format: "resting drift %.2f mm", drift)) }
    } else {
      failures.append("resting drift was never measured")
    }
    if frameRate, round.afterRest.droppedFramesPerSecond > PassMark.droppedFramesPerSecond {
      failures.append(String(format: "%.1f dropped frames per second", round.afterRest.droppedFramesPerSecond))
    }
    var judged = round
    judged.failures = failures
    return judged
  }

  /// Waits until the page has rendered at least `minimumFramesPerSecond` for `steadySeconds` in a
  /// row. Right after launch a simulator can render at 2 fps while it loads; physics then runs
  /// behind page time and round 1 would measure the loading, not the page.
  static func warmUp(
    stage: PageStage,
    minimumFramesPerSecond: Int = 20,
    steadySeconds: Int = 2,
    giveUpAfter: Duration = .seconds(60)
  ) async {
    let giveUp = ContinuousClock.now + giveUpAfter
    var steady = 0
    var lastCount = stage.frameCount
    while steady < steadySeconds, ContinuousClock.now < giveUp {
      try? await Task.sleep(for: .seconds(1))
      let count = stage.frameCount
      steady = count - lastCount >= minimumFramesPerSecond ? steady + 1 : 0
      lastCount = count
    }
  }

  /// Waits until `done` or until `seconds` of page time have passed.
  private static func waitUntil(
    seconds: Double,
    stage: PageStage,
    _ done: (PageReading) -> Bool
  ) async -> PageReading {
    let deadline = stage.clock + seconds
    // A page that stops rendering would never reach its page-time deadline.
    let giveUp = Date.now.addingTimeInterval(seconds * 10)
    var reading = stage.currentReading()
    while !done(reading), stage.clock < deadline, Date.now < giveUp {
      try? await Task.sleep(for: .milliseconds(20))
      reading = stage.currentReading()
    }
    return reading
  }

  /// Waits for `seconds` of page time.
  private static func pause(_ seconds: Double, stage: PageStage) async {
    let end = stage.clock + seconds
    let giveUp = Date.now.addingTimeInterval(seconds * 10)
    while stage.clock < end, Date.now < giveUp {
      try? await Task.sleep(for: .milliseconds(10))
    }
  }
}
