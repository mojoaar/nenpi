import Foundation
import Testing
@testable import NenpiCore

struct UsageHistoryTests {
  private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

  private func calendar() -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar
  }

  private func sample(
    at date: Date,
    used: String,
    resetAt: Date?
  ) -> UsageHistorySample {
    UsageHistorySample(
      provider: .commandCode,
      timestamp: date,
      monthlyUsed: Money(amount: Decimal(string: used)!, currency: "USD"),
      monthlyCap: Money(amount: 100, currency: "USD"),
      monthlyResetAt: resetAt
    )
  }

  @Test func dailySpendHandlesDeltasResetAndSameDaySum() {
    let cal = calendar()
    let day0 = cal.startOfDay(for: t0)
    let day1 = cal.date(byAdding: .day, value: 1, to: day0)!
    let day2 = cal.date(byAdding: .day, value: 2, to: day0)!
    let reset1 = day0.addingTimeInterval(7 * 24 * 3600)
    let reset2 = day1.addingTimeInterval(7 * 24 * 3600)
    let samples = [
      sample(at: day0.addingTimeInterval(3600), used: "10", resetAt: reset1),
      sample(at: day0.addingTimeInterval(7200), used: "13", resetAt: reset1),
      sample(at: day0.addingTimeInterval(10800), used: "15", resetAt: reset1),
      sample(at: day1.addingTimeInterval(3600), used: "16.5", resetAt: reset1),
      sample(at: day1.addingTimeInterval(7200), used: "3", resetAt: reset2),
      sample(at: day2.addingTimeInterval(3600), used: "3.25", resetAt: reset2)
    ]
    let result = UsageHistoryAggregator.dailySpend(samples: samples, calendar: cal)
    #expect(result.map(\.day) == [day0, day1, day2])
    #expect(result.map(\.amount.amount) == [5, Decimal(string: "4.5")!, Decimal(string: "0.25")!])
  }

  @Test func storeRecordPrunesAndClears() {
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
      .appendingPathComponent("history.json")
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let store = UsageHistoryStore(fileURL: url)
    let reset = t0.addingTimeInterval(24 * 3600)
    func snapshot(at date: Date, used: Decimal) -> ProviderSnapshot {
      ProviderSnapshot(
        provider: .commandCode,
        planName: "GOAT",
        accountName: nil,
        windows: [
          UsageWindow(
            id: .monthly,
            value: .money(
              used: Money(amount: used, currency: "USD"),
              cap: Money(amount: 100, currency: "USD"),
              remaining: nil
            ),
            resetAt: reset,
            isLimited: false
          )
        ],
        updatedAt: date
      )
    }
    store.record(snapshot: snapshot(at: t0, used: 10))
    store.record(snapshot: snapshot(at: t0, used: 10))
    #expect(store.load().count == 1)

    let later = t0.addingTimeInterval(91 * 24 * 3600)
    store.record(snapshot: snapshot(at: later, used: 25))
    #expect(store.load().map(\.timestamp) == [later])
    store.clear(provider: .commandCode)
    #expect(store.load().isEmpty)
  }

  @Test @MainActor func usageStoreRecordsSuccessfulRefreshesOnly() async {
    let clock = MutableClock(t0)
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
      .appendingPathComponent("history.json")
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let history = UsageHistoryStore(fileURL: url)
    let reset = t0.addingTimeInterval(24 * 3600)
    func snapshot(used: Decimal, at date: Date) -> ProviderSnapshot {
      ProviderSnapshot(
        provider: .commandCode,
        planName: "GOAT",
        accountName: nil,
        windows: [
          UsageWindow(
            id: .monthly,
            value: .money(
              used: Money(amount: used, currency: "USD"),
              cap: Money(amount: 100, currency: "USD"),
              remaining: nil
            ),
            resetAt: reset,
            isLimited: false
          )
        ],
        updatedAt: date
      )
    }
    let provider = FakeUsageProvider(id: .commandCode, result: .success(snapshot(used: 4, at: t0)))
    let store = UsageStore(
      providers: [provider],
      credentials: FakeCredentialResolver(),
      enabled: [.commandCode],
      history: history,
      now: { clock.now }
    )
    var snapshotUpdates = 0
    store.onSnapshotUpdated = { _, _ in snapshotUpdates += 1 }
    await store.refreshAll()
    #expect(history.load().count == 1)
    #expect(snapshotUpdates == 1)

    clock.now = t0.addingTimeInterval(600)
    provider.result = .success(snapshot(used: 6, at: clock.now))
    await store.refreshAll()
    #expect(history.load().count == 2)
    #expect(snapshotUpdates == 2)
    let spends = store.dailySpend(for: .commandCode, since: t0, calendar: calendar())
    #expect(spends.count == 1)
    #expect(spends[0].amount.amount == 2)

    clock.now = t0.addingTimeInterval(1200)
    provider.result = .failure(.network)
    await store.refreshAll()
    #expect(history.load().count == 2)
    #expect(snapshotUpdates == 2)
  }
}
