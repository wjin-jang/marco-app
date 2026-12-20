import Foundation
import Observation

/// What a page measures about itself, so the debug overlay, the self-test and the simulator
/// checks can all judge it by the same numbers.
public struct PageReading: Sendable, Equatable, Codable {
  /// Items planned for the page, whether or not they have arrived yet.
  public var items = 0
  /// Items let go onto the page and lying within its edges.
  public var onPage = 0
  /// Items let go onto the page whose centre is now outside the walls. Should always be 0.
  public var offPage = 0
  /// Items being slid in from the edge right now.
  public var sliding = 0
  /// Items still waiting off-screen for their turn.
  public var waiting = 0
  /// Items that escaped the page and were slid back in from the edge.
  public var escapes = 0
  /// Items whose first frame was inside the screen. Should always be 0.
  public var seenAppearing = 0
  /// Items that came in from the other side to the one asked for. Should always be 0.
  public var wrongSide = 0
  /// Seconds from the arrival being asked for to the last item being let go onto the page.
  public var arrivalSeconds: Double?
  /// The furthest any item moved, in millimetres, over the last 3 s of stillness.
  public var restingDriftMillimetres: Double?
  /// How many 3 s stillness windows have been measured since the arrival began.
  public var driftWindows = 0
  /// Frames that took more than 1.5 times the usual frame time, per second.
  public var droppedFramesPerSecond: Double = 0
  /// Frames drawn per second since the arrival began.
  public var framesPerSecond: Double = 0
  /// The strongest upward toss since the last reading, in g. For checking the motion sensors.
  public var peakToss: Double = 0
  /// The strongest sideways push since the last reading, in g.
  public var peakPush: Double = 0
  /// The side items were last asked to come in from.
  public var side: EntrySide?

  public init() {}

  /// True when every planned item is on the page and nothing is waiting or sliding.
  public var isSettledOnPage: Bool {
    items > 0 && onPage == items && offPage == 0 && sliding == 0 && waiting == 0
  }

  /// One line per value, for the debug overlay.
  public var lines: [String] {
    var lines = [
      "items \(items)  on \(onPage)  off \(offPage)",
      "sliding \(sliding)  waiting \(waiting)",
      "escapes \(escapes)  seen \(seenAppearing)  wrong side \(wrongSide)",
      String(format: "%.0f fps, dropped %.1f/s", framesPerSecond, droppedFramesPerSecond),
      String(format: "motion: push %.1f g, toss %.1f g", peakPush, peakToss),
    ]
    if let arrivalSeconds { lines.append(String(format: "arrival %.2f s", arrivalSeconds)) }
    if let restingDriftMillimetres { lines.append(String(format: "resting drift %.2f mm", restingDriftMillimetres)) }
    return lines
  }
}

/// The latest ``PageReading``, published a few times a second for SwiftUI.
@MainActor
@Observable
public final class PageMetrics {
  public internal(set) var reading = PageReading()

  public init() {}
}
