import Foundation
import Testing
@testable import NenpiCore

struct FormattersTests {
  private let fmt = Formatters(timeZone: TimeZone(identifier: "UTC")!)
  private func date(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }
  private func money(_ s: String) -> Money { Money(amount: Decimal(string: s)!, currency: "USD") }

  @Test func isoDateAnd24HourClock() {
    let d = date("2026-12-23T14:05:00Z")
    #expect(fmt.date(d) == "2026-12-23")
    #expect(fmt.time(d) == "14:05")
    #expect(fmt.dateTime(d) == "2026-12-23 14:05")
  }
  @Test func resetDateUsesTimeForSameLocalDayOnly() {
    let now = date("2026-12-23T14:30:00Z")
    #expect(fmt.resetDate(date("2026-12-23T19:40:00Z"), now: now) == "19:40")
    #expect(fmt.resetDate(date("2026-12-27T11:10:00Z"), now: now) == "2026-12-27 11:10")
    let tokyo = Formatters(timeZone: TimeZone(identifier: "Asia/Tokyo")!)
    // 14:30Z is 23:30 on Dec 23 in Tokyo; 15:30Z is 00:30 on Dec 24 there.
    #expect(tokyo.resetDate(date("2026-12-23T14:45:00Z"), now: now) == "23:45")
    #expect(tokyo.resetDate(date("2026-12-23T15:30:00Z"), now: now) == "2026-12-24 00:30")
  }
  @Test func percentRoundsToWholeNumbers() {
    #expect(fmt.percent(99) == "99%")
    #expect(fmt.percent(99.6) == "100%")
    #expect(fmt.percent(0) == "0%")
  }
  @Test func usagePercentFloorsToWholeNumbers() {
    #expect(fmt.usagePercent(0) == "0%")
    #expect(fmt.usagePercent(89.9) == "89%")
    #expect(fmt.usagePercent(90) == "90%")
    #expect(fmt.usagePercent(99.6) == "99%")
    #expect(fmt.usagePercent(100) == "100%")
    #expect(fmt.usagePercent(150.9) == "150%")
  }
  @Test func moneyFormattingAndConverterSeam() {
    #expect(MoneyFormatter().string(from: money("14.19")) == "$14.19")
    let doubled = MoneyFormatter(converter: CurrencyConverter { m in
      Money(amount: m.amount * 2, currency: m.currency)
    })
    #expect(doubled.string(from: money("14.19")) == "$28.38")
  }
}
