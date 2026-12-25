import Foundation
import Testing
@testable import NenpiCore

struct WidgetSupportTests {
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

  @Test func providerChooserTieKeepsFirstEnabledProvider() {
    let cards = [
      ProviderCardState(provider: .commandCode, snapshot: snapshot(.commandCode, percent: 50), state: .ok),
      ProviderCardState(provider: .openCodeGo, snapshot: snapshot(.openCodeGo, percent: 50), state: .ok)
    ]
    #expect(WidgetProviderChooser.selectedCard(from: cards, selection: nil)?.provider == .commandCode)
  }

  @Test func publishedStateRoundTripsAllCardStates() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = WidgetSharedFileStore(directory: directory)
    #expect(store.load() == nil)
    let oldDate = Date(timeIntervalSince1970: 1_800_000_000)
    let snapshot = snapshot(.commandCode, percent: 40)
    let settings = WidgetSharedSettings(
      language: AppLanguage.da.rawValue,
      enabledProviders: [.commandCode, .deepSeek],
      showExtraCredits: false,
      showCountdownForecast: false,
      openCodePlan: .goPlus,
      showCommandCodeDollars: false
    )
    let cards = [
      ProviderCardState(provider: .commandCode, snapshot: snapshot, state: .ok),
      ProviderCardState(provider: .openCodeGo, snapshot: nil, state: .loading),
      ProviderCardState(provider: .deepSeek, snapshot: nil, state: .stale(errorKey: "state.missingKey", lastSuccess: oldDate)),
      ProviderCardState(provider: .deepSeek, snapshot: nil, state: .missingCredentials),
      ProviderCardState(provider: .deepSeek, snapshot: nil, state: .failed(errorKey: "error.network"))
    ]
    let forecast = UsageForecast(
      projectedLimitAt: Date(timeIntervalSince1970: 1_800_000_500),
      secondsToLimit: 500
    )
    let state = WidgetPublishedState(
      settings: settings,
      cards: cards,
      forecasts: [.commandCode: [.fiveHour: forecast]]
    )
    #expect(store.save(state))
    let loaded = try #require(store.load())
    #expect(loaded == state)
    #expect(loaded.settings == settings)
    #expect(loaded.cards.map(\.card) == cards)
    #expect(loaded.cards.first?.forecasts == [.fiveHour: forecast])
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
