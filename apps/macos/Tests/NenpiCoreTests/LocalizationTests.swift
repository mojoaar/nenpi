import Foundation
import Testing
@testable import NenpiCore

struct LocalizationTests {
  private var localeCodes: [String] {
    AppLanguage.allCases.map(\.rawValue).filter { $0 != AppLanguage.system.rawValue }
  }

  @Test func allLocaleKeyParity() throws {
    let en = try TestPaths.localeTable("en")
    #expect(!en.isEmpty)
    for code in localeCodes {
      let table = try TestPaths.localeTable(code)
      #expect(Set(table.keys) == Set(en.keys), "\(code)")
      for language in AppLanguage.allCases {
        let key = "language.\(language.rawValue)"
        #expect(!(table[key] ?? "").isEmpty, "\(code): \(key)")
      }
    }
  }
  @Test func placeholdersMatchAcrossLocales() throws {
    let en = try TestPaths.localeTable("en")
    func holders(_ s: String) -> Set<String> {
      Set(s.components(separatedBy: "{").dropFirst().compactMap { $0.components(separatedBy: "}").first })
    }
    for code in localeCodes {
      let table = try TestPaths.localeTable(code)
      for key in en.keys {
        #expect(holders(en[key]!) == holders(table[key]!), "\(code): \(key)")
      }
    }
  }
  @Test func languageResolution() throws {
    #expect(Localization.resolveCode(language: .system, preferred: ["da-DK", "en-US"]) == "da")
    #expect(Localization.resolveCode(language: .system, preferred: ["de-DE"]) == "de")
    #expect(Localization.resolveCode(language: .system, preferred: ["es-MX"]) == "es")
    #expect(Localization.resolveCode(language: .system, preferred: ["fr-CA"]) == "fr")
    #expect(Localization.resolveCode(language: .system, preferred: ["it-IT"]) == "it")
    #expect(Localization.resolveCode(language: .system, preferred: ["sv-SE"]) == "sv")
    #expect(Localization.resolveCode(language: .system, preferred: ["nb-NO"]) == "nb")
    #expect(Localization.resolveCode(language: .system, preferred: ["no-NO"]) == "nb")
    #expect(Localization.resolveCode(language: .system, preferred: ["ja-JP"]) == "en")
    #expect(Localization.resolveCode(language: .system, preferred: ["ja-JP", "fr-FR"]) == "fr")
    #expect(Localization.resolveCode(language: .system, preferred: ["nn-NO"]) == "en")
    #expect(Localization.resolveCode(language: .en, preferred: ["da-DK"]) == "en")
    #expect(Localization.resolveCode(language: .de, preferred: ["da-DK"]) == "de")
    let da = try Localization.load(language: .da, preferred: ["en-US"], directory: TestPaths.localesDirectory)
    #expect(da.languageCode == "da")
    #expect(da.t("provider.commandCode") == "Command Code")
    for code in ["de", "es", "fr", "it", "sv", "nb"] {
      let loc = try Localization.load(language: AppLanguage(rawValue: code)!, preferred: [], directory: TestPaths.localesDirectory)
      #expect(loc.languageCode == code)
      #expect(loc.t("provider.commandCode") == "Command Code")
      #expect(!loc.t("action.refresh").isEmpty)
    }
  }
  @Test func placeholderSubstitutionAndMissingKey() {
    let loc = Localization(table: ["x": "{0} of {1}", "y": "{0} · {0}"], languageCode: "en")
    #expect(loc.t("x", ["$1.00", "$2.00"]) == "$1.00 of $2.00")
    #expect(loc.t("y", ["a"]) == "a · a")
    #expect(loc.t("missing") == "missing")
  }
}
