import Foundation
import Testing
@testable import NenpiCore

struct LocalizationTests {
  @Test func englishAndDanishKeyParity() throws {
    let en = try TestPaths.localeTable("en"), da = try TestPaths.localeTable("da")
    #expect(!en.isEmpty)
    #expect(Set(en.keys) == Set(da.keys))
  }
  @Test func placeholdersMatchAcrossLocales() throws {
    let en = try TestPaths.localeTable("en"), da = try TestPaths.localeTable("da")
    func holders(_ s: String) -> Set<String> {
      Set(s.components(separatedBy: "{").dropFirst().compactMap { $0.components(separatedBy: "}").first })
    }
    for key in en.keys { #expect(holders(en[key]!) == holders(da[key]!), "\(key)") }
  }
  @Test func languageResolution() throws {
    #expect(Localization.resolveCode(language: .system, preferred: ["da-DK", "en-US"]) == "da")
    #expect(Localization.resolveCode(language: .system, preferred: ["de-DE"]) == "en")
    #expect(Localization.resolveCode(language: .en, preferred: ["da-DK"]) == "en")
    let da = try Localization.load(language: .da, preferred: ["en-US"], directory: TestPaths.localesDirectory)
    #expect(da.languageCode == "da")
    #expect(da.t("provider.commandCode") == "Command Code")
  }
  @Test func placeholderSubstitutionAndMissingKey() {
    let loc = Localization(table: ["x": "{0} of {1}", "y": "{0} · {0}"], languageCode: "en")
    #expect(loc.t("x", ["$1.00", "$2.00"]) == "$1.00 of $2.00")
    #expect(loc.t("y", ["a"]) == "a · a")
    #expect(loc.t("missing") == "missing")
  }
}
