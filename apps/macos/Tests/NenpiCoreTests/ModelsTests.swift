import Foundation
import Testing
@testable import NenpiCore

struct ModelsTests {
  private func money(_ s: String) -> Money { Money(amount: Decimal(string: s)!, currency: "USD") }
  private func window(_ value: WindowValue, limited: Bool = false) -> UsageWindow {
    UsageWindow(id: .fiveHour, value: value, resetAt: nil, isLimited: limited)
  }
  @Test func moneyFractionClampedAndReached() {
    let w = window(.money(used: money("14.19"), cap: money("14"), remaining: nil))
    #expect(abs(w.fraction! - 1.0135) < 0.001)
    #expect(abs(w.barFraction! - 1.0) < 0.0001)
    #expect(w.level == .reached)
    #expect(w.isExceeded)
  }
  @Test func extremeValuesNeverCrashOrOverflow() {
    let zeroCap = window(.money(used: money("10"), cap: money("0"), remaining: nil))
    #expect(zeroCap.fraction == nil); #expect(zeroCap.barFraction == nil)
    #expect(zeroCap.level == .normal)
    let negative = window(.money(used: money("-5"), cap: money("10"), remaining: nil))
    #expect(negative.barFraction == 0); #expect(negative.level == .normal)
    let over = window(.percent(130))
    #expect(abs(over.fraction! - 1.3) < 0.0001); #expect(over.barFraction == 1)
    #expect(over.level == .reached)
    let noCap = window(.money(used: money("3"), cap: nil, remaining: nil))
    #expect(noCap.fraction == nil)
    let credits = window(.remainingCredits(money("55.80")))
    #expect(credits.fraction == nil); #expect(credits.level == .normal)
    #expect(credits.isBalanceOnly)
    #expect(!window(.percent(50)).isBalanceOnly)
    #expect(!window(.money(used: money("10"), cap: money("20"), remaining: nil)).isBalanceOnly)
  }
  @Test func thresholdsAndLimitedFlag() {
    #expect(window(.percent(89.9)).level == .normal)
    #expect(window(.percent(90)).level == .warning)
    #expect(window(.percent(99)).level == .warning)
    #expect(!window(.percent(99)).isExceeded)
    #expect(window(.percent(99.9)).level == .warning)
    #expect(window(.percent(100)).level == .reached)
    #expect(window(.percent(10), limited: true).level == .reached)
    #expect(window(.percent(10), limited: true).isExceeded)
  }
  @Test func legacyProviderDetailsDecodeWithoutBalanceFlag() throws {
    let data = Data(#"{"belowThreshold":false,"spendLimits":[]}"#.utf8)
    let details = try JSONDecoder().decode(ProviderDetails.self, from: data)
    #expect(details.balanceUnavailable == false)
    #expect(details.balanceBreakdowns.isEmpty)
    #expect(details.spendLimits.isEmpty)
  }

  @Test func providerDetailsRoundTripKeepsBalanceBreakdowns() throws {
    let details = ProviderDetails(balanceBreakdowns: [
      PrepaidBalanceBreakdown(
        granted: Money(amount: Decimal(string: "2.50")!, currency: "USD"),
        toppedUp: Money(amount: Decimal(string: "10.00")!, currency: "USD")
      )
    ])
    let decoded = try JSONDecoder().decode(ProviderDetails.self, from: JSONEncoder().encode(details))
    #expect(decoded.balanceBreakdowns == details.balanceBreakdowns)
  }

  @Test func providerErrorKeys() {
    #expect(ProviderError.unauthorized.messageKey == "error.unauthorized")
    #expect(ProviderError.forbidden.messageKey == "error.forbidden")
    #expect(ProviderError.network.messageKey == "error.network")
    #expect(ProviderError.server(503).messageKey == "error.server")
    #expect(ProviderError.decode.messageKey == "error.decode")
    #expect(ProviderError.missingCredentials.messageKey == "error.missingCredentials")
    #expect(ProviderError.unknown.messageKey == "error.unknown")
  }
}
