#!/usr/bin/env swift
// Turns the photo fixtures into plain grey JPEGs that carry each fixture's location and date, and
// adds them to the booted iOS Simulator's Photos library. This tests photo backfill through the
// real PhotoKit path without touching a real library.
//
// The images are flat grey rectangles: placeholders for metadata, not pictures.
//
// Usage: scripts/photo-fixtures.swift            (writes .build/photo-fixtures and adds them)
//        scripts/photo-fixtures.swift --no-add   (only writes the files)

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct Fixtures: Decodable {
  struct Photo: Decodable {
    var id: String
    var latitude: Double
    var longitude: Double
    var takenAt: Date
  }

  var photos: [Photo]
}

let root = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "..").standardized
let source = root.appending(path: "Packages/MarcoKit/Tests/PhotoScannerTests/Fixtures/photo-fixtures.json")
let output = root.appending(path: ".build/photo-fixtures")

let decoder = JSONDecoder()
decoder.dateDecodingStrategy = .iso8601
let fixtures = try decoder.decode(Fixtures.self, from: Data(contentsOf: source))
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

let exifDate = DateFormatter()
exifDate.locale = Locale(identifier: "en_US_POSIX")
exifDate.timeZone = TimeZone(identifier: "UTC")
exifDate.dateFormat = "yyyy:MM:dd HH:mm:ss"

var written: [String] = []
for (index, photo) in fixtures.photos.enumerated() {
  let width = 600
  let height = 400
  guard
    let context = CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
  else { fatalError("Couldn't create a drawing context") }
  // A different flat grey per photo, so they are easy to tell apart in Photos.
  context.setFillColor(gray: 0.35 + 0.05 * Double(index % 10), alpha: 1)
  context.fill(CGRect(x: 0, y: 0, width: width, height: height))
  guard let image = context.makeImage() else { fatalError("Couldn't make image \(photo.id)") }

  let url = output.appending(path: "\(photo.id).jpg")
  guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
  else { fatalError("Couldn't write \(url.path)") }
  let date = exifDate.string(from: photo.takenAt)
  let properties: [CFString: Any] = [
    kCGImagePropertyExifDictionary: [
      kCGImagePropertyExifDateTimeOriginal: date,
      kCGImagePropertyExifDateTimeDigitized: date,
      kCGImagePropertyExifOffsetTimeOriginal: "+00:00",
    ],
    kCGImagePropertyGPSDictionary: [
      kCGImagePropertyGPSLatitude: abs(photo.latitude),
      kCGImagePropertyGPSLatitudeRef: photo.latitude >= 0 ? "N" : "S",
      kCGImagePropertyGPSLongitude: abs(photo.longitude),
      kCGImagePropertyGPSLongitudeRef: photo.longitude >= 0 ? "E" : "W",
    ],
  ]
  CGImageDestinationAddImage(destination, image, properties as CFDictionary)
  guard CGImageDestinationFinalize(destination) else { fatalError("Couldn't finish \(url.path)") }
  written.append(url.path)
}
print("Wrote \(written.count) photos to \(output.path)")

if !CommandLine.arguments.contains("--no-add") {
  let simctl = Process()
  simctl.executableURL = URL(filePath: "/usr/bin/xcrun")
  simctl.arguments = ["simctl", "addmedia", "booted"] + written
  try simctl.run()
  simctl.waitUntilExit()
  let added = simctl.terminationStatus == 0
  print(added ? "Added to the booted Simulator" : "simctl addmedia failed; is a Simulator booted?")
}
