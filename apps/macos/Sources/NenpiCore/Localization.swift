import Foundation

public enum AppLanguage: String, CaseIterable, Sendable {
  case system, en, da, de, es, fr, it, sv, nb
}

public struct Localization: Equatable, Sendable {
  public let table: [String: String]
  public let languageCode: String

  public init(table: [String: String], languageCode: String) {
    self.table = table
    self.languageCode = languageCode
  }

  public func t(_ key: String, _ args: [String] = []) -> String {
    guard var value = table[key] else { return key }
    for (index, arg) in args.enumerated() {
      value = value.replacingOccurrences(of: "{\(index)}", with: arg)
    }
    return value
  }

  public static func resolveCode(language: AppLanguage, preferred: [String]) -> String {
    guard language == .system else { return language.rawValue }
    for tag in preferred {
      let prefix = tag.lowercased()
        .split(whereSeparator: { $0 == "-" || $0 == "_" })
        .first
        .map(String.init) ?? ""
      if prefix == "nb" || prefix == "no" { return "nb" }
      if let match = AppLanguage(rawValue: prefix), match != .system { return match.rawValue }
    }
    return "en"
  }

  public static func load(language: AppLanguage, preferred: [String], directory: URL) throws -> Localization {
    let code = resolveCode(language: language, preferred: preferred)
    let data = try Data(contentsOf: directory.appendingPathComponent("\(code).json"))
    let table = try JSONDecoder().decode([String: String].self, from: data)
    return Localization(table: table, languageCode: code)
  }
}
