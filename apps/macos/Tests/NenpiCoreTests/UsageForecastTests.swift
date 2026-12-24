import Foundation
import Testing
@testable import NenpiCore

struct UsageForecastTests {
  private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

  private func snapshot(
    _ provider: ProviderID = .commandCode,
    now: Date,
    windows: [UsageWindow]
  ) -> ProviderSnapshot {
    ProviderSnapshot(
      provider: provider,
      planName: nil,
      accountName: nil,
      windows: windows,
      updatedAt: now
    )
  }

  private func moneyWindow(used: String, cap: String, resetAt: Date?) -> UsageWindow {
    UsageWindow(
      id: .fiveHour,
      value: .money(
        used: Money(amount: Decimal(string: used)!, currency: "USD"),
        cap: Money(amount: Decimal(string: cap)!, currency: "USD"),
        remaining: nil
      ),
      resetAt: resetAt,
      isLimited: false
    )
  }

  @Test func forecastsMoneyLimitBeforeReset() {
    let reset = t0.addingTimeInterval(3600)
    let previous = snapshot(now: t0, windows: [moneyWindow(used: "3", cap: "10", resetAt: reset)])
    let current = snapshot(now: t0.addingTimeInterval(600), windows: [moneyWindow(used: "5", cap: "10", resetAt: reset)])
    let result = UsageForecastCalculator.forecasts(current: current, previous: previous)
    #expect(result[.fiveHour]?.secondsToLimit == 1500)
    #expect(result[.fiveHour]?.projectedLimitAt == t0.addingTimeInterval(2100))
  }

  @Test func forecastsPercentLimitBeforeReset() {
    let reset = t0.addingTimeInterval(7200)
    let previous = snapshot(.openCodeGo, now: t0, windows: [
      UsageWindow(id: .weekly, value: .percent(20), resetAt: reset, isLimited: false)
    ])
    let current = snapshot(.openCodeGo, now: t0.addingTimeInterval(600), windows: [
      UsageWindow(id: .weekly, value: .percent(30), resetAt: reset, isLimited: false)
    ])
    let result = UsageForecastCalculator.forecasts(current: current, previous: previous)
    #expect(result[.weekly]?.secondsToLimit == 4200)
  }

  @Test func skipsForecastWhenResetArrivesFirstOrInputsChange() {
    let reset = t0.addingTimeInterval(900)
    let previous = snapshot(now: t0, windows: [moneyWindow(used: "3", cap: "10", resetAt: reset)])
    let current = snapshot(now: t0.addingTimeInterval(600), windows: [moneyWindow(used: "5", cap: "10", resetAt: reset)])
    #expect(UsageForecastCalculator.forecasts(current: current, previous: previous).isEmpty)

    let movedReset = t0.addingTimeInterval(3600)
    let moved = snapshot(now: t0.addingTimeInterval(600), windows: [moneyWindow(used: "5", cap: "10", resetAt: movedReset)])
    #expect(UsageForecastCalculator.forecasts(current: moved, previous: previous).isEmpty)

    let limited = snapshot(now: t0.addingTimeInterval(600), windows: [
      UsageWindow(
        id: .fiveHour,
        value: .money(
          used: Money(amount: 10, currency: "USD"),
          cap: Money(amount: 10, currency: "USD"),
          remaining: nil
        ),
        resetAt: movedReset,
        isLimited: true
      )
    ])
    #expect(UsageForecastCalculator.forecasts(current: limited, previous: previous).isEmpty)

    let noPrevious = snapshot(now: t0.addingTimeInterval(600), windows: [moneyWindow(used: "5", cap: "10", resetAt: movedReset)])
    #expect(UsageForecastCalculator.forecasts(current: noPrevious, previous: nil).isEmpty)
  }
}
