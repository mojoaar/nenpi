import Foundation
import Testing
@testable import NenpiCore

struct SettingsFormStateTests {
  private func makeDefaults() -> (String, UserDefaults) {
    let suite = "NenpiTests.\(UUID().uuidString)"
    return (suite, UserDefaults(suiteName: suite)!)
  }

  private func makeHome() throws -> URL {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    return home
  }

  @MainActor
  private func makeModel(
    defaults: UserDefaults,
    home: URL,
    keychain: any KeychainClient
  ) -> AppModel {
    let prefs = AppPreferences(defaults: defaults)
    prefs.setEnabled(.commandCode, false)
    prefs.setEnabled(.openCodeGo, false)
    let resolver = SystemCredentialResolver(keychain: keychain, environment: [:], homeDirectory: home)
    return AppModel(
      defaults: defaults,
      keychain: keychain,
      resolver: resolver,
      providers: [],
      localeDirectory: TestPaths.localesDirectory,
      now: Date.init,
      preferredLanguages: ["en-US"]
    )
  }

  @Test @MainActor func saveAndRemoveDrafts() throws {
    let (suite, defaults) = makeDefaults()
    defer { defaults.removePersistentDomain(forName: suite) }
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    let keychain = FakeKeychain()
    let model = makeModel(defaults: defaults, home: home, keychain: keychain)
    let form = SettingsFormState()

    form.setDraft("  secret ", for: .openCodeGo)
    form.save(.openCodeGo, using: model)
    #expect(keychain.values[KeychainAccount.openCodeGo] == "secret")
    #expect(form.draft(.openCodeGo).isEmpty)
    #expect(form.saveFailures.isEmpty)

    form.remove(.openCodeGo, using: model)
    #expect(keychain.values[KeychainAccount.openCodeGo] == nil)
    #expect(form.draft(.openCodeGo).isEmpty)
  }

  @Test @MainActor func saveFailureKeepsDraftAndSetsFailure() throws {
    let (suite, defaults) = makeDefaults()
    defer { defaults.removePersistentDomain(forName: suite) }
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    let model = makeModel(defaults: defaults, home: home, keychain: FailingKeychain())
    let form = SettingsFormState()

    form.setDraft("secret", for: .openCodeGo)
    form.save(.openCodeGo, using: model)
    #expect(form.draft(.openCodeGo) == "secret")
    #expect(form.saveFailures.contains(.openCodeGo))
  }

  @Test @MainActor func organizationDraftSaveAndClear() throws {
    let (suite, defaults) = makeDefaults()
    defer { defaults.removePersistentDomain(forName: suite) }
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    let keychain = FakeKeychain([KeychainAccount.openCodeGo: "oc-key"])
    let model = makeModel(defaults: defaults, home: home, keychain: keychain)
    let form = SettingsFormState()

    #expect(form.organizationDraft(.openCodeGo, saved: model.organizationID(for: .openCodeGo)).isEmpty)
    form.setOrganizationDraft("  org_123 ", for: .openCodeGo)
    form.saveOrganizationID(.openCodeGo, using: model)
    #expect(keychain.values[KeychainAccount.openCodeOrgID] == "org_123")
    #expect(model.organizationID(for: .openCodeGo) == "org_123")
    #expect(form.organizationDraft(.openCodeGo, saved: model.organizationID(for: .openCodeGo)) == "org_123")
    #expect(form.organizationSaveFailures.isEmpty)

    let resolver = SystemCredentialResolver(keychain: keychain, environment: [:], homeDirectory: home)
    #expect(resolver.resolve(.openCodeGo).orgID == "org_123")

    form.setOrganizationDraft("", for: .openCodeGo)
    form.saveOrganizationID(.openCodeGo, using: model)
    #expect(keychain.values[KeychainAccount.openCodeOrgID] == nil)
    #expect(model.organizationID(for: .openCodeGo) == nil)
  }

  @Test @MainActor func organizationSaveFailureKeepsDraft() throws {
    let (suite, defaults) = makeDefaults()
    defer { defaults.removePersistentDomain(forName: suite) }
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    let model = makeModel(defaults: defaults, home: home, keychain: FailingKeychain())
    let form = SettingsFormState()

    form.setOrganizationDraft("org_123", for: .openCodeGo)
    form.saveOrganizationID(.openCodeGo, using: model)
    #expect(form.organizationDraft(.openCodeGo, saved: nil) == "org_123")
    #expect(form.organizationSaveFailures.contains(.openCodeGo))
  }
}
