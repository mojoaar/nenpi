import Foundation

enum AppLanguage: String, CaseIterable, Sendable {
  case system, en, da
}

struct Localization: Equatable, Sendable {
  let table: [String: String]
  let languageCode: String

  init(table: [String: String], languageCode: String) {
    self.table = table
    self.languageCode = languageCode
  }

  func t(_ key: String, _ args: [String] = []) -> String {
    guard var value = table[key] else { return key }
    for (index, arg) in args.enumerated() {
      value = value.replacingOccurrences(of: "{\(index)}", with: arg)
    }
    return value
  }

  static func resolveCode(language: AppLanguage, preferred: [String]) -> String {
    switch language {
    case .en: return "en"
    case .da: return "da"
    case .system:
      return preferred.first?.lowercased().hasPrefix("da") == true ? "da" : "en"
    }
  }

  static func load(language: AppLanguage, preferred: [String], directory: URL) throws -> Localization {
    let code = resolveCode(language: language, preferred: preferred)
    let data = try Data(contentsOf: directory.appendingPathComponent("\(code).json"))
    let table = try JSONDecoder().decode([String: String].self, from: data)
    return Localization(table: table, languageCode: code)
  }
}
