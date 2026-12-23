import Foundation
import Testing
@testable import NenpiCore

struct DisplayStyleTests {
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  private func window(
    _ id: WindowID,
    _ value: WindowValue,
    limited: Bool = false
  ) -> UsageWindow {
    UsageWindow(id: id, value: value, resetAt: nil, isLimited: limited)
  }

  private func snapshot(_ windows: [UsageWindow]) -> ProviderSnapshot {
    ProviderSnapshot(
      provider: .commandCode,
      planName: "GOAT",
      accountName: "mojoaar",
      windows: windows,
      updatedAt: now
    )
  }

  @Test func styleCasesAndLabelKeys() {
    #expect(DisplayStyle.allCases == [.cards, .focus, .rings, .dense])
    #expect(DisplayStyle.cards.labelKey == "display.cards")
    #expect(DisplayStyle.focus.labelKey == "display.focus")
    #expect(DisplayStyle.rings.labelKey == "display.rings")
    #expect(DisplayStyle.dense.labelKey == "display.dense")
  }

  @Test func preferencesDefaultToCardsAndPersistStyle() {
    let suite = "NenpiTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }

    let preferences = AppPreferences(defaults: defaults)
    #expect(preferences.displayStyle == .cards)
    preferences.setDisplayStyle(.rings)
    #expect(AppPreferences(defaults: defaults).displayStyle == .rings)

    defaults.set("unknown-style", forKey: "displayStyle")
    #expect(AppPreferences(defaults: defaults).displayStyle == .cards)
  }

  @Test @MainActor func appModelLoadsAndPersistsDisplayStyle() throws {
    let suite = "NenpiTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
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
    #expect(model.displayStyle == .cards)
    model.setDisplayStyle(.dense)
    #expect(model.displayStyle == .dense)
    #expect(AppPreferences(defaults: defaults).displayStyle == .dense)

    let reloaded = make()
    #expect(reloaded.displayStyle == .dense)
  }

  @Test func focusWindowPrefersLevelThenFractionThenOrder() {
    let money14 = Money(amount: Decimal(string: "14.19")!, currency: "USD")
    let cap14 = Money(amount: 14, currency: "USD")

    let limited = window(.fiveHour, .percent(50), limited: true)
    let warningHigh = window(.weekly, .percent(95))
    let warningLow = window(.monthly, .percent(92))
    #expect(snapshot([warningHigh, limited, warningLow]).focusWindow?.id == .fiveHour)

    #expect(snapshot([warningLow, warningHigh]).focusWindow?.id == .weekly)
    let tieA = window(.weekly, .percent(95))
    let tieB = window(.monthly, .percent(95))
    #expect(snapshot([tieA, tieB]).focusWindow?.id == .weekly)

    let reachedMoney = window(.fiveHour, .money(used: money14, cap: cap14, remaining: nil))
    #expect(snapshot([reachedMoney]).focusWindow?.id == .fiveHour)

    let remaining = window(.monthly, .remainingCredits(money14))
    #expect(snapshot([window(.weekly, .percent(10)), remaining]).focusWindow?.id == .weekly)
    #expect(snapshot([remaining]).focusWindow?.id == .monthly)
    #expect(snapshot([]).focusWindow == nil)

    let limitedNoFraction = window(.monthly, .remainingCredits(money14), limited: true)
    #expect(snapshot([warningHigh, limitedNoFraction]).focusWindow?.id == .monthly)

    let overCap = window(.weekly, .percent(120))
    let limitedLow = window(.fiveHour, .percent(50), limited: true)
    #expect(snapshot([limitedLow, overCap]).focusWindow?.id == .weekly)
  }
}
