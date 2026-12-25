import Foundation
import Testing
@testable import NenpiCore

struct WidgetSupportTests {
  @Test func sharedSettingsRoundTripAndDefaults() {
    let keychain = FakeKeychain()
    let expected = WidgetSharedSettings(
      language: AppLanguage.da.rawValue,
      enabledProviders: [.commandCode, .deepSeek],
      showExtraCredits: false,
      showCountdownForecast: false,
      openCodePlan: .goPlus,
      showCommandCodeDollars: false
    )
    #expect(expected.save(keychain: keychain))
    #expect(WidgetSharedSettings.load(keychain: keychain) == expected)
    #expect(WidgetSharedSettings.load(keychain: FakeKeychain()) == WidgetSharedSettings())
    #expect(WidgetSharedSettings.load(keychain: keychain).enabledSet == [.commandCode, .deepSeek])
    #expect(expected.languageSetting == .da)
  }

  @Test func sharedSettingsFallbackOnBadVersionAndDeniedKeychain() {
    let keychain = FakeKeychain()
    let stale = WidgetSharedSettings(version: 0, language: AppLanguage.de.rawValue)
    #expect(stale.save(keychain: keychain))
    #expect(WidgetSharedSettings.load(keychain: keychain) == WidgetSharedSettings())

    let denied = FakeKeychain()
    denied.deniedAccounts = [WidgetSharedSettings.keychainAccount]
    #expect(WidgetSharedSettings.load(keychain: denied) == WidgetSharedSettings())
  }

  @Test func keychainOnlyResolverUsesKeychainAndOrgID() {
    let keychain = FakeKeychain([
      KeychainAccount.commandCode: " cc-key ",
      KeychainAccount.openCodeGo: "oc-key",
      KeychainAccount.openCodeOrgID: " org-1 ",
      KeychainAccount.deepSeek: ""
    ])
    let resolver = KeychainOnlyCredentialResolver(keychain: keychain)
    #expect(resolver.resolve(.commandCode) == ResolvedCredentials(apiKey: "cc-key", source: .keychain, orgID: nil))
    #expect(resolver.resolve(.openCodeGo) == ResolvedCredentials(apiKey: "oc-key", source: .keychain, orgID: "org-1"))
    #expect(resolver.resolve(.deepSeek).isMissing)

    let denied = FakeKeychain()
    denied.deniedAccounts = [KeychainAccount.deepSeek]
    #expect(KeychainOnlyCredentialResolver(keychain: denied).resolve(.deepSeek).keychainDenied)
  }

  @Test func providerChooserHonorsSelectionAndUrgency() {
    let cards = [
      ProviderCardState(provider: .commandCode, snapshot: snapshot(.commandCode, percent: 30), state: .ok),
      ProviderCardState(provider: .openCodeGo, snapshot: snapshot(.openCodeGo, percent: 95), state: .ok),
      ProviderCardState(provider: .deepSeek, snapshot: snapshot(.deepSeek, balance: "12.50"), state: .ok)
    ]
    #expect(WidgetProviderChooser.selectedCard(from: cards, selection: .deepSeek)?.provider == .deepSeek)
    #expect(WidgetProviderChooser.selectedCard(from: cards, selection: .commandCode)?.provider == .commandCode)
    #expect(WidgetProviderChooser.selectedCard(from: cards, selection: nil)?.provider == .openCodeGo)
    #expect(WidgetProviderChooser.selectedCard(from: Array(cards.prefix(2)), selection: nil)?.provider == .openCodeGo)
    #expect(WidgetProviderChooser.selectedCard(from: [], selection: nil) == nil)
  }

  @Test func cachedSnapshotsSurviveMissingCredentialsOrFetchFailure() {
    let oldDate = Date(timeIntervalSince1970: 1_800_000_000)
    let old = ProviderSnapshot(
      provider: .commandCode,
      planName: nil,
      accountName: nil,
      windows: [UsageWindow(id: .fiveHour, value: .percent(40), resetAt: nil, isLimited: false)],
      updatedAt: oldDate
    )
    let previous = [
      ProviderCardState(provider: .commandCode, snapshot: old, state: .ok),
      ProviderCardState(provider: .deepSeek, snapshot: nil, state: .missingCredentials)
    ]
    let current = [
      ProviderCardState(provider: .commandCode, snapshot: nil, state: .missingCredentials),
      ProviderCardState(provider: .deepSeek, snapshot: nil, state: .failed(errorKey: "error.network"))
    ]
    let preserved = WidgetCachedSnapshotPreserver.preserve(previous: previous, current: current)
    #expect(preserved[0].snapshot == old)
    #expect(preserved[0].state == .stale(errorKey: "state.missingKey", lastSuccess: oldDate))
    #expect(preserved[1].snapshot == nil)
    #expect(preserved[1].state == .failed(errorKey: "error.network"))
  }

  @Test func providerChooserTieKeepsFirstEnabledProvider() {
    let cards = [
      ProviderCardState(provider: .commandCode, snapshot: snapshot(.commandCode, percent: 50), state: .ok),
      ProviderCardState(provider: .openCodeGo, snapshot: snapshot(.openCodeGo, percent: 50), state: .ok)
    ]
    #expect(WidgetProviderChooser.selectedCard(from: cards, selection: nil)?.provider == .commandCode)
  }

  @Test func cacheLocationSavesSnapshots() {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("cache.json")
    let expected = snapshot(.deepSeek, balance: "12.50")
    WidgetCacheLocation.save(snapshots: [.deepSeek: expected], to: url)
    #expect(UsageCache(fileURL: url).load() == [.deepSeek: expected])
  }

  private func snapshot(_ provider: ProviderID, percent: Double) -> ProviderSnapshot {
    ProviderSnapshot(
      provider: provider,
      planName: nil,
      accountName: nil,
      windows: [
        UsageWindow(id: .fiveHour, value: .percent(percent), resetAt: nil, isLimited: false)
      ],
      updatedAt: Date(timeIntervalSince1970: 1_800_000_000)
    )
  }

  private func snapshot(_ provider: ProviderID, balance: String) -> ProviderSnapshot {
    ProviderSnapshot(
      provider: provider,
      planName: nil,
      accountName: nil,
      windows: [
        UsageWindow(
          id: .balanceUSD,
          value: .remainingCredits(Money(amount: Decimal(string: balance)!, currency: "USD")),
          resetAt: nil,
          isLimited: false
        )
      ],
      updatedAt: Date(timeIntervalSince1970: 1_800_000_000)
    )
  }
}
