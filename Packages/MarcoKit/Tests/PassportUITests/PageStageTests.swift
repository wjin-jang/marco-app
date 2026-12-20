import Foundation
import Testing

@testable import PassportUI

@Suite("Page stage arrival plan")
struct ArrivalPlanTests {
  let page = PageStage.pageSize(aspect: 0.46)

  @Test("Every item starts fully past the edge it comes from, moving onto the page", arguments: EntrySide.allCases)
  func startsOffScreen(side: EntrySide) {
    let slots = ArrivalPlan.slots(count: 30, page: page, side: side, physics: .standard)
    #expect(slots.count == 30)
    for slot in slots {
      let reach = ArrivalPlan.maxReach
      let start = ArrivalPlan.start(for: slot, reach: reach, page: page, side: side)
      #expect(abs(start.x) - reach >= page.x / 2, "no part of it is inside the screen")
      #expect(start.y >= reach, "clear of the page in any orientation")
      #expect(slot.velocity.x * side.sign < 0, "moving onto the page")
      #expect(slot.slideSpin.x == 0 && slot.slideSpin.z == 0, "turns flat while sliding, so it can't dip into the page")
    }
  }

  @Test("Lanes stay inside the top and bottom edges")
  func lanesInside() {
    for slot in ArrivalPlan.slots(count: 30, page: page, side: .right, physics: .standard) {
      #expect(abs(slot.lane) <= page.y / 2 - ArrivalPlan.maxReach + 0.0001)
    }
  }

  @Test("Neighbours in time arrive on different lanes")
  func neighboursApart() {
    let slots = ArrivalPlan.slots(count: 30, page: page, side: .left, physics: .standard)
    for (first, second) in zip(slots, slots.dropFirst()) {
      #expect(abs(first.lane - second.lane) >= ArrivalPlan.maxReach, "items \(first.index) and \(second.index)")
    }
  }

  @Test("Items start one after another at the configured interval")
  func timing() {
    var physics = PagePhysics.standard
    physics.entryInterval = 0.1
    let slots = ArrivalPlan.slots(count: 5, page: page, side: .right, physics: physics)
    #expect(slots.map(\.startTime) == [0, 0.1, 0.2, 0.30000000000000004, 0.4])
  }

  @Test("Thirty items finish arriving within the pass mark")
  @MainActor
  func thirtyInTime() {
    let physics = PagePhysics.standard
    let lastStart = physics.entryDelay + Double(29) * physics.entryInterval
    // The slowest slide covers about two reaches at 0.8 of the entry speed.
    let slide = Double(4 * ArrivalPlan.maxReach / (0.8 * physics.entrySpeed))
    #expect(lastStart + slide < PageSelfTest.PassMark.arrivalSeconds)
  }
}

@Suite("Resting drift")
struct DriftWatchTests {
  @Test("Measures the furthest any item moves over one window, after settling")
  func measures() {
    var watch = DriftWatch()
    var clock = 0.0
    var x: Float = 0
    while clock < 6 {
      watch.update(calm: true, clock: clock, positions: ["a": [x, 0, 0]])
      clock += 0.1
      x += 0.000_1
    }
    let millimetres = watch.lastMillimetres ?? 0
    #expect(watch.windows == 1)
    #expect(millimetres > 2.8 && millimetres < 3.2, "0.1 mm per frame for 3 s is about 3 mm, got \(millimetres)")
  }

  @Test("Any movement of the phone restarts the measurement")
  func restartsWhenNotCalm() {
    var watch = DriftWatch()
    watch.update(calm: true, clock: 0, positions: ["a": .zero])
    watch.update(calm: true, clock: 2, positions: ["a": .zero])
    watch.update(calm: false, clock: 3, positions: ["a": .zero])
    watch.update(calm: true, clock: 3.5, positions: ["a": .zero])
    watch.update(calm: true, clock: 5, positions: ["a": .zero])
    #expect(watch.windows == 0)
  }
}

@Suite("Frame rate")
struct FrameWatchTests {
  @Test("A steady 60 fps with the odd fast frame has no stutters")
  func steadySixty() {
    var watch = FrameWatch()
    for frame in 0..<600 { watch.record(frame.isMultiple(of: 50) ? 1 / 120 : 1 / 60) }
    #expect(watch.droppedPerSecond == 0)
    #expect(abs(watch.framesPerSecond - 61) < 2)
  }

  @Test("Long frames at 120 fps count as stutters")
  func stuttersAtOneTwenty() {
    var watch = FrameWatch()
    for frame in 0..<1_200 { watch.record(frame.isMultiple(of: 100) ? 1 / 30 : 1 / 120) }
    #expect(watch.usualFrameTime == 1.0 / 120)
    #expect(watch.droppedPerSecond > 1 && watch.droppedPerSecond < 2)
  }
}

@Suite("Self-test pass marks")
@MainActor
struct SelfTestJudgingTests {
  func round(_ edit: (inout PageSelfTest.Round) -> Void) -> PageSelfTest.Round {
    var settled = PageReading()
    settled.items = 30
    settled.onPage = 30
    settled.arrivalSeconds = 2
    settled.restingDriftMillimetres = 0.2
    var round = PageSelfTest.Round(
      number: 1, side: .right, afterArrival: settled, afterShaking: settled, afterRest: settled, failures: [])
    edit(&round)
    return PageSelfTest.judged(round)
  }

  @Test("A clean round passes")
  func clean() {
    #expect(round { _ in }.passed)
  }

  @Test("Each pass mark fails a round on its own")
  func failures() {
    #expect(!round { $0.afterArrival.onPage = 29 }.passed)
    #expect(!round { $0.afterArrival.arrivalSeconds = 2.6 }.passed)
    #expect(!round { $0.afterArrival.seenAppearing = 1 }.passed)
    #expect(!round { $0.afterArrival.wrongSide = 1 }.passed)
    #expect(!round { $0.afterShaking.offPage = 1 }.passed)
    #expect(!round { $0.afterRest.restingDriftMillimetres = 1.5 }.passed)
    #expect(!round { $0.afterRest.restingDriftMillimetres = nil }.passed)
    #expect(!round { $0.afterRest.droppedFramesPerSecond = 2 }.passed)
  }

  @Test("Dropped frames are not judged where the frame rate means nothing")
  func frameRateOptional() {
    var slow = round { _ in }
    slow.afterRest.droppedFramesPerSecond = 20
    #expect(!PageSelfTest.judged(slow, frameRate: true).passed)
    #expect(PageSelfTest.judged(slow, frameRate: false).passed)
  }

  @Test("The console line says PASS or FAIL first, then the JSON")
  func consoleLine() {
    let report = PageSelfTest.Report(items: 30, judgesFrameRate: true, rounds: [round { _ in }])
    #expect(report.consoleLine.hasPrefix("MARCO-SELFTEST PASS {"))
  }
}
