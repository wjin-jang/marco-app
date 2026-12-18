import Catalogue
import Collection
import SwiftUI

/// The whole app: a full-screen passport of cover, ID page, then one page per visit.
/// Every page is a plain placeholder until Woojin's handmade art exists.
///
/// Paper is always paper: the passport stays light in Dark Mode. The app also opts out of Dark Mode
/// in its Info.plist (`UIUserInterfaceStyle = Light`), so the status bar and sheets match.
public struct PassportView: View {
  public var book: PassportBook
  public var catalogue: Catalogue
  @State private var selection = 0
  /// Swiping forward brings the next page in from the right, so its items slide in from the right.
  @State private var entryEdge: HorizontalEdge = .trailing

  public init(book: PassportBook, catalogue: Catalogue) {
    self.book = book
    self.catalogue = catalogue
  }

  public var body: some View {
    TabView(selection: $selection) {
      CoverPage().tag(0)
      IDPage(stats: book.stats).tag(1)
      ForEach(Array(book.pages.enumerated()), id: \.element.id) { index, page in
        VisitPageView(page: page, catalogue: catalogue, isCurrent: selection == index + 2, entryEdge: entryEdge)
          .tag(index + 2)
      }
    }
    .onChange(of: selection) { old, new in
      entryEdge = new >= old ? .trailing : .leading
    }
    #if os(iOS)
      .tabViewStyle(.page(indexDisplayMode: .never))
    #endif
    .ignoresSafeArea()
    .environment(\.colorScheme, .light)
  }
}

struct CoverPage: View {
  var body: some View {
    ZStack {
      Color(white: 0.2).ignoresSafeArea()
      VStack(spacing: 12) {
        Text("MARCO")
          .font(.system(.largeTitle, design: .serif, weight: .bold))
          .tracking(8)
        Text("Swipe to open")
          .font(.footnote)
          .foregroundStyle(.secondary)
      }
      .foregroundStyle(.white)
    }
  }
}

/// A playful traveller card. Deliberately unlike a real passport: no machine-readable zone,
/// no emblems, no document numbers.
struct IDPage: View {
  var stats: PassportBook.Stats

  var body: some View {
    ZStack {
      Color(white: 0.96).ignoresSafeArea()
      VStack(alignment: .leading, spacing: 16) {
        Text("Traveller")
          .font(.system(.title, design: .serif, weight: .semibold))
        Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 10) {
          row("Countries", "\(stats.countries)")
          row("Collectibles", "\(stats.collectibles)")
          row("First trip", stats.firstTrip.map(Self.format) ?? "Not yet")
          row("Latest trip", stats.latestTrip.map(Self.format) ?? "Not yet")
        }
      }
      .padding(32)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func row(_ label: String, _ value: String) -> some View {
    GridRow {
      Text(label).foregroundStyle(.secondary)
      Text(value).monospacedDigit()
    }
  }

  static func format(_ date: Date) -> String {
    date.formatted(date: .abbreviated, time: .omitted)
  }
}

struct VisitPageView: View {
  var page: VisitPage
  var catalogue: Catalogue
  var isCurrent: Bool
  var entryEdge: HorizontalEdge

  var body: some View {
    ZStack {
      PageSurfaceView.paper.ignoresSafeArea()
      PageSceneView(
        collectibles: page.items.compactMap { catalogue.collectible(id: $0.collectibleID) },
        surface: PageSurfaceArt(page: page, catalogue: catalogue),
        isActive: isCurrent,
        entryEdge: entryEdge
      )
      .ignoresSafeArea()
    }
  }
}
