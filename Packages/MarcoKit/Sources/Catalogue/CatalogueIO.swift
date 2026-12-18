import Foundation

extension Catalogue {
  /// The catalogue bundled with this build.
  public static func bundled() throws -> Catalogue {
    guard let url = Bundle.module.url(forResource: "catalogue", withExtension: "json") else {
      throw CocoaError(.fileNoSuchFile)
    }
    return try load(from: url)
  }

  public static func load(from url: URL) throws -> Catalogue {
    try decode(Data(contentsOf: url))
  }

  public static func decode(_ data: Data) throws -> Catalogue {
    try JSONDecoder().decode(Catalogue.self, from: data)
  }

  /// Stable, diff-friendly JSON so catalogue changes review well in pull requests.
  public func encoded() throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    var data = try encoder.encode(self)
    data.append(0x0A)
    return data
  }

  public func write(to url: URL) throws {
    try encoded().write(to: url, options: .atomic)
  }
}
