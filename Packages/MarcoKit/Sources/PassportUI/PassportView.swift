import Catalogue
import Collection
import SwiftUI

/// The whole app: a full-screen passport of cover, ID page, then one page per visit.
/// Every page is a plain placeholder until Woojin's handmade art exists.
public struct PassportView: View {
  public var book: PassportBook
  public var catalogue: Catalogue
  @State private var selection = 0

  public init(book: PassportBook, catalogue: Catalogue) {
    self.book = book
    self.catalogue = catalogue
  }

  public var body: some View {
    TabView(selection: $selection) {
      CoverPage().tag(0)
      IDPage(stats: book.stats).tag(1)
      ForEach(Array(book.pages.enumerated()), id: \.element.id) { index, page in
        VisitPageView(page: page, catalogue: catalogue).tag(index + 2)
      }
    }
    #if os(iOS)
      .tabViewStyle(.page(indexDisplayMode: .never))
    #endif
    .ignoresSafeArea()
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

  var body: some View {
    ZStack(alignment: .top) {
      Color(white: 0.95).ignoresSafeArea()
      PageSceneView(collectibles: page.items.compactMap { catalogue.collectible(id: $0.collectibleID) })
        .ignoresSafeArea()
      PlaceholderStamps(page: page, countryName: catalogue.country(code: page.countryCode)?.name)
        .padding(.top, 60)
        .allowsHitTesting(false)
    }
  }
}

/// Typeset text standing in for the handmade arrival and departure stamps.
struct PlaceholderStamps: View {
  var page: VisitPage
  var countryName: String?

  var body: some View {
    HStack(alignment: .top) {
      stamp("ARRIVED", page.arrival)
      Spacer()
      if let departure = page.departure { stamp("DEPARTED", departure) }
    }
    .padding(.horizontal, 24)
    .overlay(alignment: .top) {
      Text(countryName ?? page.countryCode)
        .font(.system(.headline, design: .serif))
        .padding(.top, 4)
    }
  }

  private func stamp(_ title: String, _ date: Date) -> some View {
    VStack(spacing: 2) {
      Text(title).font(.caption2.weight(.bold))
      Text(date.formatted(date: .numeric, time: .omitted)).font(.caption2.monospacedDigit())
    }
    .padding(6)
    .overlay(RoundedRectangle(cornerRadius: 4).stroke(lineWidth: 1.5))
    .foregroundStyle(.secondary)
  }
}
