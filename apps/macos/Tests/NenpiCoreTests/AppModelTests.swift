import Foundation
import Testing
@testable import NenpiCore

final class FailingKeychain: KeychainClient, @unchecked Sendable {
  var deleteCalls = 0

  func read(service: String, account: String) -> KeychainReadResult { .missing }
  func save(_ value: String, service: String, account: String) -> Bool { false }
  func delete(service: String, account: String) { deleteCalls += 1 }
}

struct AppModelTests {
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
  private func waitFor(_ condition: @escaping () -> Bool) async {
    for _ in 0..<200 {
      if condition() { return }
      try? await Task.sleep(nanoseconds: 1_000_000)
    }
  }

  @Test @MainActor func testInitLoadsPreferencesAndLocalization() throws {
    let (suite, defaults) = makeDefaults()
    defer { defaults.removePersistentDomain(forName: suite) }
    let prefs = AppPreferences(defaults: defaults)
    prefs.setEnabled(.openCodeGo, false)
    prefs.setLanguage(.da)
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    let keychain = FakeKeychain()
    let resolver = SystemCredentialResolver(keychain: keychain, environment: [:], homeDirectory: home)
    let cc = FakeUsageProvider(id: .commandCode, result: .success(snapshot(.commandCode, now: Date())))
    let oc = FakeUsageProvider(id: .openCodeGo, result: .success(snapshot(.openCodeGo, now: Date())))

    let model = AppModel(
      defaults: defaults,
      keychain: keychain,
      resolver: resolver,
      providers: [cc, oc],
      localeDirectory: TestPaths.localesDirectory,
      now: Date.init,
      preferredLanguages: ["en-US"]
    )

    #expect(model.enabledProviders == Set([.commandCode]))
    #expect(model.store.enabled == Set([.commandCode]))
    #expect(model.store.cards.map(\.provider) == [.commandCode])
    #expect(model.language == .da)
    #expect(model.localization.languageCode == "da")
    #expect(model.localization.t("settings.title") == "Nenpi-indstillinger")
    #expect(model.credentialRevision == 0)
  }

  @Test @MainActor func testSetLanguagePersistsAndReloads() throws {
    let (suite, defaults) = makeDefaults()
    defer { defaults.removePersistentDomain(forName: suite) }
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    let keychain = FakeKeychain()
    let resolver = SystemCredentialResolver(keychain: keychain, environment: [:], homeDirectory: home)
    let make: () -> AppModel = {
      AppModel(
        defaults: defaults,
        keychain: keychain,
        resolver: resolver,
        providers: [],
        localeDirectory: TestPaths.localesDirectory,
        now: Date.init,
        preferredLanguages: ["en-US"]
      )
    }

    let model = make()
    model.setLanguage(.en)
    #expect(model.localization.t("settings.title") == "Nenpi Settings")
    #expect(AppPreferences(defaults: defaults).language == .en)

    model.setLanguage(.da)
    #expect(model.language == .da)
    #expect(model.localization.t("settings.title") == "Nenpi-indstillinger")
    #expect(AppPreferences(defaults: defaults).language == .da)

    let reloaded = make()
    #expect(reloaded.language == .da)
    #expect(reloaded.localization.languageCode == "da")
  }

  @Test @MainActor func testSaveKeyTrimsRejectsEmptyAndPersistsForBothProviders() throws {
    let (suite, defaults) = makeDefaults()
    defer { defaults.removePersistentDomain(forName: suite) }
    let prefs = AppPreferences(defaults: defaults)
    prefs.setEnabled(.commandCode, false)
    prefs.setEnabled(.openCodeGo, false)
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    let keychain = FakeKeychain()
    let resolver = SystemCredentialResolver(keychain: keychain, environment: [:], homeDirectory: home)
    let cc = FakeUsageProvider(id: .commandCode, result: .success(snapshot(.commandCode, now: Date())))
    let oc = FakeUsageProvider(id: .openCodeGo, result: .success(snapshot(.openCodeGo, now: Date())))
    let model = AppModel(
      defaults: defaults,
      keychain: keychain,
      resolver: resolver,
      providers: [cc, oc],
      localeDirectory: TestPaths.localesDirectory,
      now: Date.init,
      preferredLanguages: ["en-US"]
    )

    #expect(model.saveKey("  \n", for: .openCodeGo) == false)
    #expect(keychain.values[KeychainAccount.commandCode] == nil)
    #expect(keychain.values[KeychainAccount.openCodeGo] == nil)
    #expect(model.credentialSource(for: .openCodeGo) == nil)
    #expect(model.saveKey("\t command-key \n", for: .commandCode) == true)
    #expect(keychain.values[KeychainAccount.commandCode] == "command-key")
    #expect(model.credentialSource(for: .commandCode) == .keychain)
    #expect(model.saveKey("  open-key ", for: .openCodeGo) == true)
    #expect(keychain.values[KeychainAccount.openCodeGo] == "open-key")
    #expect(model.credentialSource(for: .openCodeGo) == .keychain)
    #expect(model.credentialRevision == 2)
    #expect(cc.calls.isEmpty)
    #expect(oc.calls.isEmpty)
  }

  @Test @MainActor func testSaveKeyFailureReturnsFalseAndDoesNotChangeState() throws {
    let (suite, defaults) = makeDefaults()
    defer { defaults.removePersistentDomain(forName: suite) }
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    let keychain = FailingKeychain()
    let resolver = SystemCredentialResolver(keychain: keychain, environment: [:], homeDirectory: home)
    let model = AppModel(
      defaults: defaults,
      keychain: keychain,
      resolver: resolver,
      providers: [],
      localeDirectory: TestPaths.localesDirectory,
      now: Date.init,
      preferredLanguages: ["en-US"]
    )

    #expect(model.saveKey("secret", for: .openCodeGo) == false)
    #expect(model.credentialRevision == 0)
    #expect(model.credentialSource(for: .openCodeGo) == nil)
    #expect(keychain.deleteCalls == 0)
  }

  @Test @MainActor func testSaveKeyRefreshesOnlyEnabledProvider() async throws {
    let (suite, defaults) = makeDefaults()
    defer { defaults.removePersistentDomain(forName: suite) }
    let prefs = AppPreferences(defaults: defaults)
    prefs.setEnabled(.commandCode, false)
    prefs.setEnabled(.openCodeGo, true)
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    let keychain = FakeKeychain()
    let resolver = SystemCredentialResolver(keychain: keychain, environment: [:], homeDirectory: home)
    let clock = MutableClock()
    let cc = FakeUsageProvider(id: .commandCode, result: .success(snapshot(.commandCode, now: clock.now)))
    let oc = FakeUsageProvider(id: .openCodeGo, result: .success(snapshot(.openCodeGo, now: clock.now)))
    let model = AppModel(
      defaults: defaults,
      keychain: keychain,
      resolver: resolver,
      providers: [cc, oc],
      localeDirectory: TestPaths.localesDirectory,
      now: { clock.now },
      preferredLanguages: ["en-US"]
    )

    #expect(model.saveKey("open-key", for: .openCodeGo) == true)
    await waitFor { oc.calls.count == 1 && model.store.cards.first?.state == .ok }
    #expect(oc.calls.count == 1)
    #expect(oc.calls.first == clock.now)
    #expect(model.store.cards.first?.state == .ok)

    #expect(model.saveKey("command-key", for: .commandCode) == true)
    try? await Task.sleep(nanoseconds: 20_000_000)
    #expect(cc.calls.isEmpty)
  }

  @Test @MainActor func testRemoveKeyDeletesAndRefreshesToMissing() async throws {
    let (suite, defaults) = makeDefaults()
    defer { defaults.removePersistentDomain(forName: suite) }
    let prefs = AppPreferences(defaults: defaults)
    prefs.setEnabled(.commandCode, true)
    prefs.setEnabled(.openCodeGo, true)
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    let keychain = FakeKeychain([
      KeychainAccount.commandCode: "cc-key",
      KeychainAccount.openCodeGo: "oc-key",
      KeychainAccount.openCodeOrgID: "org_123"
    ])
    let resolver = SystemCredentialResolver(keychain: keychain, environment: [:], homeDirectory: home)
    let cc = FakeUsageProvider(id: .commandCode, result: .success(snapshot(.commandCode, now: Date())))
    let oc = FakeUsageProvider(id: .openCodeGo, result: .success(snapshot(.openCodeGo, now: Date())))
    let model = AppModel(
      defaults: defaults,
      keychain: keychain,
      resolver: resolver,
      providers: [cc, oc],
      localeDirectory: TestPaths.localesDirectory,
      now: Date.init,
      preferredLanguages: ["en-US"]
    )

    model.removeKey(for: .openCodeGo)
    #expect(keychain.values[KeychainAccount.openCodeGo] == nil)
    #expect(keychain.values[KeychainAccount.openCodeOrgID] == nil)
    #expect(model.credentialSource(for: .openCodeGo) == nil)
    #expect(model.credentialRevision == 1)
    await waitFor { model.store.cards.first { $0.provider == .openCodeGo }?.state == .missingCredentials }
    #expect(model.store.cards.first { $0.provider == .openCodeGo }?.state == .missingCredentials)
    #expect(oc.calls.isEmpty)

    model.removeKey(for: .commandCode)
    #expect(keychain.values[KeychainAccount.commandCode] == nil)
    #expect(model.credentialSource(for: .commandCode) == nil)
    #expect(model.credentialRevision == 2)
    await waitFor { model.store.cards.first { $0.provider == .commandCode }?.state == .missingCredentials }
    #expect(model.store.cards.first { $0.provider == .commandCode }?.state == .missingCredentials)
    #expect(cc.calls.isEmpty)
  }

  @Test @MainActor func testSetEnabledPersistsAndUpdatesStore() async throws {
    let (suite, defaults) = makeDefaults()
    defer { defaults.removePersistentDomain(forName: suite) }
    let prefs = AppPreferences(defaults: defaults)
    prefs.setEnabled(.commandCode, false)
    prefs.setEnabled(.openCodeGo, false)
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    let keychain = FakeKeychain([KeychainAccount.openCodeGo: "open-key"])
    let resolver = SystemCredentialResolver(keychain: keychain, environment: [:], homeDirectory: home)
    let clock = MutableClock()
    let cc = FakeUsageProvider(id: .commandCode, result: .success(snapshot(.commandCode, now: clock.now)))
    let oc = FakeUsageProvider(id: .openCodeGo, result: .success(snapshot(.openCodeGo, now: clock.now)))
    let model = AppModel(
      defaults: defaults,
      keychain: keychain,
      resolver: resolver,
      providers: [cc, oc],
      localeDirectory: TestPaths.localesDirectory,
      now: { clock.now },
      preferredLanguages: ["en-US"]
    )

    #expect(model.enabledProviders.isEmpty)
    #expect(model.store.cards.isEmpty)

    model.setEnabled(.openCodeGo, true)
    #expect(model.enabledProviders == Set([.openCodeGo]))
    #expect(AppPreferences(defaults: defaults).enabledProviders == Set([.openCodeGo]))
    await waitFor { model.store.cards.map(\.provider) == [.openCodeGo] && model.store.cards.first?.state == .ok }
    #expect(model.store.enabled == Set([.openCodeGo]))
    #expect(model.store.cards.map(\.provider) == [.openCodeGo])
    #expect(oc.calls.count == 1)
    #expect(cc.calls.isEmpty)

    model.setEnabled(.openCodeGo, false)
    #expect(model.enabledProviders.isEmpty)
    #expect(AppPreferences(defaults: defaults).enabledProviders.isEmpty)
    await waitFor { model.store.cards.isEmpty && model.store.enabled.isEmpty }
    #expect(model.store.cards.isEmpty)
    #expect(model.store.enabled.isEmpty)
    #expect(oc.calls.count == 1)
  }

  @Test @MainActor func testCredentialSourceIsCachedBetweenMutations() throws {
    let (suite, defaults) = makeDefaults()
    defer { defaults.removePersistentDomain(forName: suite) }
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    let keychain = FakeKeychain([
      KeychainAccount.commandCode: "cc-key",
      KeychainAccount.openCodeGo: "oc-key"
    ])
    let resolver = SystemCredentialResolver(keychain: keychain, environment: [:], homeDirectory: home)
    let model = AppModel(
      defaults: defaults,
      keychain: keychain,
      resolver: resolver,
      providers: [],
      localeDirectory: TestPaths.localesDirectory,
      now: Date.init,
      preferredLanguages: ["en-US"]
    )

    let baseline = keychain.readCount
    #expect(model.credentialSource(for: .commandCode) == .keychain)
    #expect(model.credentialSource(for: .openCodeGo) == .keychain)
    #expect(model.credentialSource(for: .openCodeGo) == .keychain)
    #expect(keychain.readCount == baseline)

    #expect(model.saveKey("new-cc-key", for: .commandCode))
    let afterSave = keychain.readCount
    #expect(model.credentialSource(for: .commandCode) == .keychain)
    #expect(keychain.readCount == afterSave)
  }

  @Test @MainActor func testDetailPreferencesLoadAndPersist() throws {
    let (suite, defaults) = makeDefaults()
    defer { defaults.removePersistentDomain(forName: suite) }
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    let make: () -> AppModel = {
      AppModel(
        defaults: defaults,
        keychain: FakeKeychain(),
        resolver: SystemCredentialResolver(keychain: FakeKeychain(), environment: [:], homeDirectory: home),
        providers: [],
        localeDirectory: TestPaths.localesDirectory,
        now: Date.init,
        preferredLanguages: ["en-US"]
      )
    }
    let model = make()
    #expect(model.showExtraCredits)
    #expect(model.showCountdownForecast)
    #expect(model.openCodePlan == .auto)
    #expect(!model.limitNotificationsEnabled)
    #expect(model.showCommandCodeDollars)
    model.setShowExtraCredits(false)
    model.setShowCountdownForecast(false)
    model.setOpenCodePlan(.goTeams)
    model.setLimitNotificationsEnabled(true)
    model.setShowCommandCodeDollars(false)

    let reloaded = make()
    #expect(!reloaded.showExtraCredits)
    #expect(!reloaded.showCountdownForecast)
    #expect(reloaded.openCodePlan == .goTeams)
    #expect(reloaded.limitNotificationsEnabled)
    #expect(!reloaded.showCommandCodeDollars)
  }

  @Test @MainActor func testMissingLocaleDirectoryFallsBackToEmptyEnglishTable() throws {
    let (suite, defaults) = makeDefaults()
    defer { defaults.removePersistentDomain(forName: suite) }
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    let missingDirectory = home.appendingPathComponent("nope")
    let model = AppModel(
      defaults: defaults,
      keychain: FakeKeychain(),
      resolver: SystemCredentialResolver(keychain: FakeKeychain(), environment: [:], homeDirectory: home),
      providers: [],
      localeDirectory: missingDirectory,
      now: Date.init,
      preferredLanguages: ["en-US"]
    )

    #expect(model.localization.languageCode == "en")
    #expect(model.localization.table.isEmpty)
    #expect(model.localization.t("settings.title") == "settings.title")
  }

  @Test @MainActor func testWidgetSettingsSync() throws {
    let (suite, defaults) = makeDefaults()
    defer { defaults.removePersistentDomain(forName: suite) }
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    let keychain = FakeKeychain()
    let widgetDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: widgetDirectory) }
    let widgetStore = WidgetSharedFileStore(directory: widgetDirectory)
    let model = AppModel(
      defaults: defaults,
      keychain: keychain,
      resolver: SystemCredentialResolver(keychain: keychain, environment: [:], homeDirectory: home),
      providers: [],
      localeDirectory: TestPaths.localesDirectory,
      now: Date.init,
      preferredLanguages: ["en-US"], widgetFileStore: widgetStore
    )

    #expect(widgetStore.load()?.settings == WidgetSharedSettings())
    var callbacks = 0
    model.onWidgetSettingsChanged = { callbacks += 1 }

    model.setLanguage(.da)
    model.setShowExtraCredits(false)
    model.setShowCountdownForecast(false)
    model.setOpenCodePlan(.go)
    model.setShowCommandCodeDollars(false)
    model.setEnabled(.deepSeek, true)
    model.setEnabled(.openCodeGo, false)

    let updated = try #require(widgetStore.load()?.settings)
    #expect(updated.language == AppLanguage.da.rawValue)
    #expect(updated.enabledSet == [.commandCode, .deepSeek])
    #expect(!updated.showExtraCredits)
    #expect(!updated.showCountdownForecast)
    #expect(updated.openCodePlan == .go)
    #expect(!updated.showCommandCodeDollars)
    #expect(callbacks == 7)
    #expect(keychain.saveCount == 0)
    #expect(keychain.values.isEmpty)

    #expect(model.saveKey(" secret-key ", for: .deepSeek))
    #expect(callbacks == 8)
    model.removeKey(for: .deepSeek)
    #expect(callbacks == 9)
    #expect(model.saveOrganizationID("org-1", for: .openCodeGo))
    #expect(callbacks == 10)
    #expect(model.saveOrganizationID("", for: .openCodeGo))
    #expect(callbacks == 11)
  }
}
