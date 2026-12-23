import Foundation

enum TestPaths {
  static var repoRoot: URL {
    URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent()
  }

  static var localesDirectory: URL {
    repoRoot.appendingPathComponent("shared/locales")
  }

  static var fixturesDirectory: URL {
    repoRoot.appendingPathComponent("apps/macos/Tests/NenpiCoreTests/Fixtures")
  }

  static func localeTable(_ code: String) throws -> [String: String] {
    let data = try Data(contentsOf: localesDirectory.appendingPathComponent("\(code).json"))
    return try JSONDecoder().decode([String: String].self, from: data)
  }
}
