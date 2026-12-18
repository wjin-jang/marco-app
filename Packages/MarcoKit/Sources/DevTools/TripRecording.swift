#if DEBUG
  import Catalogue
  import Foundation
  import LocationEngine

  /// The trip recorder's file formats.
  ///
  /// While recording, fixes are appended one per line to a CSV file, so a long day costs nothing
  /// extra and a crash loses at most the last line. Accuracy is kept, so a replay hits the engine
  /// exactly as the real day did. A GPX copy is written when recording stops, for Xcode's
  /// Simulate Location and for sharing.
  public enum TripRecording {
    public static let header = "timestamp,latitude,longitude,accuracy"

    /// One CSV line: Unix time in seconds, degrees, metres.
    public static func line(for fix: LocationFix) -> String {
      String(
        format: "%.3f,%.6f,%.6f,%.1f",
        fix.timestamp.timeIntervalSince1970,
        fix.coordinate.latitude,
        fix.coordinate.longitude,
        fix.horizontalAccuracy
      )
    }

    /// Reads a recording back. Skips the header and any line that does not parse, such as a line
    /// cut short by a crash.
    public static func fixes(fromCSV text: String) -> [LocationFix] {
      text.split(whereSeparator: \.isNewline).compactMap { line in
        let fields = line.split(separator: ",").compactMap { Double($0) }
        guard fields.count == 4 else { return nil }
        return LocationFix(
          coordinate: Coordinate(latitude: fields[1], longitude: fields[2]),
          horizontalAccuracy: fields[3],
          timestamp: Date(timeIntervalSince1970: fields[0])
        )
      }
    }

    /// A GPX 1.1 track with times, readable by Xcode and by ``GPXParser``.
    public static func gpx(from fixes: [LocationFix], name: String) -> String {
      // Whole seconds: GPXParser and Xcode both read plain internet date-times.
      let formatter = ISO8601DateFormatter()
      var lines = [
        #"<?xml version="1.0" encoding="UTF-8"?>"#,
        #"<gpx version="1.1" creator="Marco trip recorder" xmlns="http://www.topografix.com/GPX/1/1">"#,
        "  <trk><name>\(escaped(name))</name><trkseg>",
      ]
      for fix in fixes {
        let lat = String(format: "%.6f", fix.coordinate.latitude)
        let lon = String(format: "%.6f", fix.coordinate.longitude)
        let time = formatter.string(from: fix.timestamp)
        lines.append(#"    <trkpt lat="\#(lat)" lon="\#(lon)"><time>\#(time)</time></trkpt>"#)
      }
      lines += ["  </trkseg></trk>", "</gpx>", ""]
      return lines.joined(separator: "\n")
    }

    private static func escaped(_ text: String) -> String {
      text.replacingOccurrences(of: "&", with: "&amp;")
        .replacingOccurrences(of: "<", with: "&lt;")
        .replacingOccurrences(of: ">", with: "&gt;")
    }
  }
#endif
