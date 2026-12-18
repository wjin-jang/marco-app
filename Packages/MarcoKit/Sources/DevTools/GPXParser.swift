#if DEBUG
  import Catalogue
  import Foundation
  import LocationEngine

  /// Reads GPX routes (track points or waypoints) into fixes for the simulator.
  /// Points without a `<time>` are spaced `defaultInterval` seconds apart.
  public enum GPXParser {
    public static func fixes(
      from data: Data,
      defaultInterval: TimeInterval = 20,
      start: Date = Date(timeIntervalSince1970: 1_800_000_000)
    ) throws -> [LocationFix] {
      let delegate = Delegate()
      let parser = XMLParser(data: data)
      parser.delegate = delegate
      guard parser.parse() else {
        throw parser.parserError ?? CocoaError(.fileReadCorruptFile)
      }
      // Prefer the track if there is one; otherwise use waypoints (Xcode's GPX format).
      let points = delegate.trackPoints.isEmpty ? delegate.waypoints : delegate.trackPoints
      var clock = start
      return points.map { point in
        let timestamp = point.time ?? clock
        clock = timestamp + defaultInterval
        return LocationFix(coordinate: point.coordinate, timestamp: timestamp)
      }
    }

    struct Point {
      var coordinate: Coordinate
      var time: Date?
    }

    private final class Delegate: NSObject, XMLParserDelegate {
      var trackPoints: [Point] = []
      var waypoints: [Point] = []
      private var current: Point?
      private var currentIsTrack = false
      private var text = ""
      private let dateParser = ISO8601DateFormatter()

      func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
      ) {
        text = ""
        guard elementName == "trkpt" || elementName == "wpt" || elementName == "rtept" else { return }
        guard let lat = attributeDict["lat"].flatMap(Double.init), let lon = attributeDict["lon"].flatMap(Double.init)
        else { return }
        current = Point(coordinate: Coordinate(latitude: lat, longitude: lon))
        currentIsTrack = elementName != "wpt"
      }

      func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
      }

      func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
      ) {
        switch elementName {
        case "time":
          current?.time = dateParser.date(from: text.trimmingCharacters(in: .whitespacesAndNewlines))
        case "trkpt", "rtept", "wpt":
          if let point = current {
            if currentIsTrack { trackPoints.append(point) } else { waypoints.append(point) }
          }
          current = nil
        default:
          break
        }
      }
    }
  }
#endif
