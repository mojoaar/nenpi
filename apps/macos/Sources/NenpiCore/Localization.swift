import Foundation

public enum AppLanguage: String, CaseIterable, Sendable {
  case system, en, da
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
    switch language {
    case .en: return "en"
    case .da: return "da"
    case .system:
      return preferred.first?.lowercased().hasPrefix("da") == true ? "da" : "en"
    }
  }

  public static func load(language: AppLanguage, preferred: [String], directory: URL) throws -> Localization {
    let code = resolveCode(language: language, preferred: preferred)
    let data = try Data(contentsOf: directory.appendingPathComponent("\(code).json"))
    let table = try JSONDecoder().decode([String: String].self, from: data)
    return Localization(table: table, languageCode: code)
  }
}
