import Foundation
import Testing
@testable import NenpiCore

struct LimitAlertTrackerTests {
  private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

  private func snapshot(
    _ provider: ProviderID = .commandCode,
    value: WindowValue,
    resetAt: Date?,
    isLimited: Bool = false
  ) -> ProviderSnapshot {
    ProviderSnapshot(
      provider: provider,
      planName: nil,
      accountName: nil,
      windows: [
        UsageWindow(id: .fiveHour, value: value, resetAt: resetAt, isLimited: isLimited)
      ],
      updatedAt: t0
    )
  }

  @Test func warnsOnceThenReachedOncePerCycle() {
    var tracker = LimitAlertTracker()
    let reset = t0.addingTimeInterval(3600)
    let warning = tracker.process(snapshot: snapshot(value: .percent(92), resetAt: reset))
    #expect(warning.count == 1)
    #expect(warning[0].kind == .warning)
    #expect(warning[0].percent == 92)
    #expect(tracker.process(snapshot: snapshot(value: .percent(93), resetAt: reset)).isEmpty)

    let reached = tracker.process(snapshot: snapshot(value: .percent(100), resetAt: reset, isLimited: true))
    #expect(reached.count == 1)
    #expect(reached[0].kind == .reached)
    #expect(tracker.process(snapshot: snapshot(value: .percent(100), resetAt: reset, isLimited: true)).isEmpty)
  }

  @Test func jumpToReachedSuppressesWarningAndNewCycleRearms() {
    var tracker = LimitAlertTracker()
    let reset1 = t0.addingTimeInterval(3600)
    #expect(tracker.process(snapshot: snapshot(value: .percent(50), resetAt: reset1)).isEmpty)
    let jump = tracker.process(snapshot: snapshot(value: .percent(101), resetAt: reset1))
    #expect(jump.count == 1)
    #expect(jump[0].kind == .reached)

    let reset2 = reset1.addingTimeInterval(5 * 3600)
    #expect(tracker.process(snapshot: snapshot(value: .percent(10), resetAt: reset2)).isEmpty)
    let nextCycle = tracker.process(snapshot: snapshot(value: .percent(91), resetAt: reset2))
    #expect(nextCycle.count == 1)
    #expect(nextCycle[0].kind == .warning)
  }

  @Test func moneyThresholdsAndProviderIsolation() {
    var tracker = LimitAlertTracker()
    let reset = t0.addingTimeInterval(3600)
    let money = snapshot(.commandCode, value: .money(
      used: Money(amount: 9, currency: "USD"),
      cap: Money(amount: 10, currency: "USD"),
      remaining: nil
    ), resetAt: reset)
    let alerts = tracker.process(snapshot: money)
    #expect(alerts.count == 1)
    #expect(alerts[0].kind == .warning)
    #expect(alerts[0].percent == 90)

    let openCode = tracker.process(snapshot: snapshot(.openCodeGo, value: .percent(95), resetAt: reset))
    #expect(openCode.count == 1)
    #expect(openCode[0].provider == .openCodeGo)
  }

  @Test func seedOnlySuppressesCurrentCycle() {
    var tracker = LimitAlertTracker()
    let reset = t0.addingTimeInterval(3600)
    #expect(tracker.process(snapshot: snapshot(value: .percent(96), resetAt: reset), seedOnly: true).isEmpty)
    #expect(tracker.process(snapshot: snapshot(value: .percent(96), resetAt: reset)).isEmpty)
    let nextCycle = tracker.process(snapshot: snapshot(value: .percent(91), resetAt: reset.addingTimeInterval(18_000)))
    #expect(nextCycle.count == 1)
  }

  @Test func stateStoreRoundTripAndCorruptFallback() throws {
    let suite = "NenpiTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let store = LimitAlertStateStore(defaults: defaults)
    var tracker = LimitAlertTracker()
    _ = tracker.process(snapshot: snapshot(value: .percent(95), resetAt: t0.addingTimeInterval(3600)))
    store.save(tracker.state)
    #expect(store.load() == tracker.state)
    #expect(LimitAlertStateStore(defaults: defaults, key: "missing").load() == LimitAlertState())

    defaults.set(Data("not json".utf8), forKey: "limitAlertState")
    #expect(store.load() == LimitAlertState())
  }
}
