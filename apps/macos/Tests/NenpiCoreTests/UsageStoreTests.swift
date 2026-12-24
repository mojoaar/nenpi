import Foundation
import Testing
@testable import NenpiCore

struct UsageStoreTests {
  private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

  private func window(_ points: Double) -> UsageWindow {
    UsageWindow(id: .rolling, value: .percent(points), resetAt: nil, isLimited: false)
  }

  @Test @MainActor func testInitialStateHasEnabledProvidersInFixedOrder() {
    let clock = MutableClock(t0)
    let store = UsageStore(
      providers: [
        FakeUsageProvider(id: .openCodeGo, result: .success(snapshot(.openCodeGo, now: clock.now))),
        FakeUsageProvider(id: .commandCode, result: .success(snapshot(.commandCode, now: clock.now)))
      ],
      credentials: FakeCredentialResolver(),
      enabled: [.openCodeGo, .commandCode],
      now: { clock.now }
    )

    #expect(store.cards.map(\.provider) == [.commandCode, .openCodeGo])
    #expect(store.cards.allSatisfy { $0.state == .loading && $0.snapshot == nil })
    #expect(store.lastUpdated == nil)
  }

  @Test @MainActor func testRefreshAllSuccess() async {
    let clock = MutableClock(t0)
    let cc = FakeUsageProvider(id: .commandCode, result: .success(snapshot(.commandCode, now: t0, windows: [window(100)])))
    let oc = FakeUsageProvider(id: .openCodeGo, result: .success(snapshot(.openCodeGo, now: t0, windows: [window(0)])))
    let store = UsageStore(
      providers: [oc, cc],
      credentials: FakeCredentialResolver(),
      enabled: [.commandCode, .openCodeGo],
      now: { clock.now }
    )

    await store.refreshAll()

    #expect(store.cards.allSatisfy { $0.state == .ok })
    #expect(store.lastUpdated == clock.now)
    #expect(store.summary.limitsReached == 1)
    #expect(store.summary.providersNotRefreshing == 0)
    #expect(store.summary.statusKey == "status.limitReached")
    #expect(store.summary.statusArguments == ["1"])
  }

  @Test @MainActor func testFailureIsIsolatedAndStaleKeepsSnapshot() async {
    let clock = MutableClock(t0)
    let cc = FakeUsageProvider(id: .commandCode, result: .success(snapshot(.commandCode, now: t0, windows: [window(10)])))
    let oc = FakeUsageProvider(id: .openCodeGo, result: .success(snapshot(.openCodeGo, now: t0, windows: [window(10)])))
    let store = UsageStore(
      providers: [cc, oc],
      credentials: FakeCredentialResolver(),
      enabled: [.commandCode, .openCodeGo],
      now: { clock.now }
    )
    await store.refreshAll()

    clock.now = t0.addingTimeInterval(60)
    cc.result = .failure(.network)
    oc.result = .success(snapshot(.openCodeGo, now: clock.now, windows: [window(10)]))
    await store.refreshAll()

    let ccCard = store.cards.first { $0.provider == .commandCode }!
    #expect(ccCard.state == .stale(errorKey: "error.network", lastSuccess: t0))
    #expect(ccCard.snapshot == snapshot(.commandCode, now: t0, windows: [window(10)]))
    #expect(store.cards.first { $0.provider == .openCodeGo }?.state == .ok)
    #expect(store.summary.providersNotRefreshing == 1)
    #expect(store.summary.statusKey == "status.providerIssue")

    let freshClock = MutableClock(t0)
    let failing = FakeUsageProvider(id: .commandCode, result: .failure(.network))
    let fresh = UsageStore(
      providers: [failing],
      credentials: FakeCredentialResolver(),
      enabled: [.commandCode],
      now: { freshClock.now }
    )
    await fresh.refreshAll()
    #expect(fresh.cards.first?.state == .failed(errorKey: "error.network"))
    #expect(fresh.cards.first?.snapshot == nil)
  }

  @Test @MainActor func testMissingCredentialsClearsSnapshotAndSkipsFetch() async {
    let clock = MutableClock(t0)
    let cc = FakeUsageProvider(id: .commandCode, result: .success(snapshot(.commandCode, now: t0, windows: [window(10)])))
    let oc = FakeUsageProvider(id: .openCodeGo, result: .success(snapshot(.openCodeGo, now: t0, windows: [window(10)])))
    let resolver = FakeCredentialResolver()
    let store = UsageStore(
      providers: [cc, oc],
      credentials: resolver,
      enabled: [.commandCode, .openCodeGo],
      now: { clock.now }
    )
    await store.refreshAll()
    let ccCalls = cc.calls.count

    resolver.credentials[.commandCode] = nil
    await store.refresh(.commandCode)

    let ccCard = store.cards.first { $0.provider == .commandCode }!
    #expect(ccCard.state == .missingCredentials)
    #expect(ccCard.snapshot == nil)
    #expect(cc.calls.count == ccCalls)
    #expect(store.cards.first { $0.provider == .openCodeGo }?.state == .ok)
  }

  @Test @MainActor func testRefreshAllFetchesProvidersConcurrently() async {
    let clock = MutableClock(t0)
    let cc = FakeUsageProvider(id: .commandCode, result: .success(snapshot(.commandCode, now: t0, windows: [window(10)])))
    let oc = FakeUsageProvider(id: .openCodeGo, result: .success(snapshot(.openCodeGo, now: t0, windows: [window(10)])))
    cc.delay = 0.2
    oc.delay = 0.2
    let store = UsageStore(
      providers: [cc, oc],
      credentials: FakeCredentialResolver(),
      enabled: [.commandCode, .openCodeGo],
      now: { clock.now }
    )

    let start = ContinuousClock.now
    await store.refreshAll()
    #expect(start.duration(to: .now) < .milliseconds(350))
    #expect(store.cards.allSatisfy { $0.state == .ok })
    #expect(cc.calls.count == 1)
    #expect(oc.calls.count == 1)
  }

  @Test @MainActor func testIsRefreshingTracksInFlightRefresh() async {
    let clock = MutableClock(t0)
    let cc = FakeUsageProvider(id: .commandCode, result: .success(snapshot(.commandCode, now: t0, windows: [window(10)])))
    cc.delay = 0.1
    let store = UsageStore(
      providers: [cc],
      credentials: FakeCredentialResolver(),
      enabled: [.commandCode],
      now: { clock.now }
    )
    #expect(!store.isRefreshing)

    let task = Task { await store.refreshAll() }
    for _ in 0..<100 where !store.isRefreshing {
      try? await Task.sleep(nanoseconds: 1_000_000)
    }
    #expect(store.isRefreshing)
    await task.value
    #expect(!store.isRefreshing)
  }

  @Test @MainActor func testKeychainDeniedIsReportedSeparatelyAndKeepsStaleSnapshot() async {
    let clock = MutableClock(t0)
    let deniedResolver = FakeCredentialResolver()
    deniedResolver.deniedProviders = [.openCodeGo]
    let oc = FakeUsageProvider(id: .openCodeGo, result: .success(snapshot(.openCodeGo, now: t0, windows: [window(10)])))
    let deniedStore = UsageStore(
      providers: [oc],
      credentials: deniedResolver,
      enabled: [.openCodeGo],
      now: { clock.now }
    )
    await deniedStore.refreshAll()
    #expect(deniedStore.cards.first?.state == .failed(errorKey: "error.keychainDenied"))
    #expect(oc.calls.isEmpty)

    let resolver = FakeCredentialResolver()
    let cc = FakeUsageProvider(id: .commandCode, result: .success(snapshot(.commandCode, now: t0, windows: [window(10)])))
    let store = UsageStore(
      providers: [cc],
      credentials: resolver,
      enabled: [.commandCode],
      now: { clock.now }
    )
    await store.refreshAll()
    resolver.deniedProviders = [.commandCode]
    await store.refresh(.commandCode)
    let card = store.cards.first { $0.provider == .commandCode }!
    #expect(card.state == .stale(errorKey: "error.keychainDenied", lastSuccess: t0))
    #expect(card.snapshot == snapshot(.commandCode, now: t0, windows: [window(10)]))
  }

  @Test @MainActor func testRefreshIfStaleThrottlesTo60s() async {
    let clock = MutableClock(t0)
    let cc = FakeUsageProvider(id: .commandCode, result: .success(snapshot(.commandCode, now: t0)))
    let store = UsageStore(
      providers: [cc],
      credentials: FakeCredentialResolver(),
      enabled: [.commandCode],
      now: { clock.now }
    )
    await store.refreshAll()
    #expect(cc.calls.count == 1)

    clock.now = t0.addingTimeInterval(59)
    await store.refreshIfStale()
    #expect(cc.calls.count == 1)

    clock.now = t0.addingTimeInterval(60)
    await store.refreshIfStale()
    #expect(cc.calls.count == 2)

    let failureClock = MutableClock(t0)
    let failing = FakeUsageProvider(id: .commandCode, result: .failure(.server(500)))
    let fresh = UsageStore(
      providers: [failing],
      credentials: FakeCredentialResolver(),
      enabled: [.commandCode],
      now: { failureClock.now }
    )
    await fresh.refreshAll()
    #expect(failing.calls.count == 1)

    failureClock.now = t0.addingTimeInterval(59)
    await fresh.refreshIfStale()
    #expect(failing.calls.count == 1)

    failureClock.now = t0.addingTimeInterval(60)
    await fresh.refreshIfStale()
    #expect(failing.calls.count == 2)
  }

  @Test @MainActor func testRefreshIfStaleBypassesThrottleWhenWindowResetPassed() async {
    let clock = MutableClock(t0)
    let resetAt = t0.addingTimeInterval(10)
    let expiring = UsageWindow(
      id: .fiveHour,
      value: .money(
        used: Money(amount: 14, currency: "USD"),
        cap: Money(amount: 14, currency: "USD"),
        remaining: nil
      ),
      resetAt: resetAt,
      isLimited: true
    )
    let cc = FakeUsageProvider(id: .commandCode, result: .success(snapshot(.commandCode, now: t0, windows: [expiring])))
    let store = UsageStore(
      providers: [cc],
      credentials: FakeCredentialResolver(),
      enabled: [.commandCode],
      now: { clock.now }
    )
    await store.refreshAll()
    #expect(cc.calls.count == 1)

    cc.result = .success(snapshot(.commandCode, now: resetAt.addingTimeInterval(1), windows: [window(10)]))
    clock.now = resetAt.addingTimeInterval(1)
    await store.refreshIfStale()
    #expect(cc.calls.count == 2)

    clock.now = resetAt.addingTimeInterval(30)
    await store.refreshIfStale()
    #expect(cc.calls.count == 2)
  }

  @Test @MainActor func testRefreshIfStaleExpiredResetStillRespectsShortRetryGap() async {
    let clock = MutableClock(t0)
    let resetAt = t0.addingTimeInterval(10)
    let expiring = UsageWindow(
      id: .fiveHour,
      value: .money(
        used: Money(amount: 14, currency: "USD"),
        cap: Money(amount: 14, currency: "USD"),
        remaining: nil
      ),
      resetAt: resetAt,
      isLimited: true
    )
    let cc = FakeUsageProvider(id: .commandCode, result: .success(snapshot(.commandCode, now: t0, windows: [expiring])))
    let store = UsageStore(
      providers: [cc],
      credentials: FakeCredentialResolver(),
      enabled: [.commandCode],
      now: { clock.now }
    )
    await store.refreshAll()
    #expect(cc.calls.count == 1)

    cc.result = .failure(.network)
    clock.now = resetAt.addingTimeInterval(1)
    await store.refreshIfStale()
    #expect(cc.calls.count == 2)

    clock.now = resetAt.addingTimeInterval(2)
    await store.refreshIfStale()
    #expect(cc.calls.count == 2)

    clock.now = resetAt.addingTimeInterval(6)
    await store.refreshIfStale()
    #expect(cc.calls.count == 3)
  }

  @Test @MainActor func testSlowRequestDoesNotOverwriteRemovedCredentials() async {
    let clock = MutableClock(t0)
    let cc = FakeUsageProvider(id: .commandCode, result: .success(snapshot(.commandCode, now: t0, windows: [window(10)])))
    cc.delay = 0.15
    let resolver = FakeCredentialResolver()
    let store = UsageStore(
      providers: [cc],
      credentials: resolver,
      enabled: [.commandCode],
      now: { clock.now }
    )

    let first = Task { await store.refresh(.commandCode) }
    while cc.calls.isEmpty {
      try? await Task.sleep(nanoseconds: 5_000_000)
    }
    resolver.credentials[.commandCode] = nil
    await store.refresh(.commandCode)
    await first.value

    let card = store.cards.first { $0.provider == .commandCode }!
    #expect(card.state == .missingCredentials)
    #expect(card.snapshot == nil)
  }

  @Test @MainActor func testSetEnabledRemovesAndFetchesOnlyEnabled() async {
    let clock = MutableClock(t0)
    let cc = FakeUsageProvider(id: .commandCode, result: .success(snapshot(.commandCode, now: t0)))
    let oc = FakeUsageProvider(id: .openCodeGo, result: .success(snapshot(.openCodeGo, now: t0)))
    let store = UsageStore(
      providers: [cc, oc],
      credentials: FakeCredentialResolver(),
      enabled: [.commandCode, .openCodeGo],
      now: { clock.now }
    )
    await store.setEnabled([.commandCode])
    #expect(store.cards.map(\.provider) == [.commandCode])
    #expect(oc.calls.isEmpty)
    let ocCallsAfterDisable = oc.calls.count
    await store.refreshAll()
    #expect(oc.calls.count == ocCallsAfterDisable)

    await store.setEnabled([.commandCode, .openCodeGo])
    #expect(store.cards.map(\.provider) == [.commandCode, .openCodeGo])
    #expect(oc.calls.count == 1)
    #expect(store.cards.first { $0.provider == .openCodeGo }?.state == .ok)
  }

  @Test func testSummaryStatuses() {
    let okCards = [
      ProviderCardState(provider: .commandCode, snapshot: snapshot(.commandCode, now: t0, windows: [window(10)]), state: .ok),
      ProviderCardState(provider: .openCodeGo, snapshot: snapshot(.openCodeGo, now: t0, windows: [window(10)]), state: .loading)
    ]
    let clear = UsageSummary.make(cards: okCards)
    #expect(clear.statusKey == "status.allClear")
    #expect(clear.statusArguments.isEmpty)
    #expect(clear.limitsReached == 0)
    #expect(clear.providersNotRefreshing == 0)

    let bothCards = [
      ProviderCardState(provider: .commandCode, snapshot: snapshot(.commandCode, now: t0, windows: [window(100)]), state: .ok),
      ProviderCardState(provider: .openCodeGo, snapshot: snapshot(.openCodeGo, now: t0), state: .failed(errorKey: "error.network"))
    ]
    let both = UsageSummary.make(cards: bothCards)
    #expect(both.statusKey == "status.both")
    #expect(both.statusArguments == ["1", "1"])

    let loadingCards = [
      ProviderCardState(provider: .commandCode, snapshot: nil, state: .loading),
      ProviderCardState(provider: .openCodeGo, snapshot: nil, state: .missingCredentials)
    ]
    let loading = UsageSummary.make(cards: loadingCards)
    #expect(loading.providersNotRefreshing == 1)
    #expect(loading.statusKey == "status.providerIssue")
    #expect(loading.statusArguments == ["1"])
  }
}

struct PreferencesTests {
  @Test func testDefaultsAndPersistence() {
    let suite = "NenpiTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }

    let preferences = AppPreferences(defaults: defaults)
    #expect(preferences.enabledProviders == Set([.commandCode, .openCodeGo]))
    #expect(preferences.language == .system)
    #expect(preferences.showExtraCredits)
    #expect(preferences.showCountdownForecast)
    #expect(preferences.openCodePlan == .auto)
    #expect(!preferences.limitNotificationsEnabled)
    #expect(preferences.showCommandCodeDollars)

    preferences.setEnabled(.openCodeGo, false)
    preferences.setLanguage(.da)
    preferences.setShowExtraCredits(false)
    preferences.setShowCountdownForecast(false)
    preferences.setOpenCodePlan(.goPlus)
    preferences.setLimitNotificationsEnabled(true)
    preferences.setShowCommandCodeDollars(false)

    let reloaded = AppPreferences(defaults: defaults)
    #expect(reloaded.enabledProviders == Set([.commandCode]))
    #expect(reloaded.language == .da)
    #expect(!reloaded.showExtraCredits)
    #expect(!reloaded.showCountdownForecast)
    #expect(reloaded.openCodePlan == .goPlus)
    #expect(reloaded.limitNotificationsEnabled)
    #expect(!reloaded.showCommandCodeDollars)
  }
}
