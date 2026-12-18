#if canImport(Photos)
  import Catalogue
  import Foundation
  import Photos

  /// Reads location and creation date from the user's photo library. Never requests image data.
  public struct PhotoKitSource: PhotoMetadataSource {
    public init() {}

    public func records(takenAfter date: Date?) async throws -> [PhotoLocationRecord] {
      let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
      guard status == .authorized || status == .limited else { return [] }

      let options = PHFetchOptions()
      options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
      if let date {
        options.predicate = NSPredicate(format: "creationDate > %@", date as NSDate)
      }
      let assets = PHAsset.fetchAssets(with: options)
      var records: [PhotoLocationRecord] = []
      assets.enumerateObjects { asset, _, _ in
        guard let location = asset.location, let created = asset.creationDate else { return }
        records.append(
          PhotoLocationRecord(
            assetID: asset.localIdentifier,
            coordinate: Coordinate(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude),
            takenAt: created
          )
        )
      }
      return records
    }
  }
#endif
