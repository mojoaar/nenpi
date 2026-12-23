import Foundation
import Testing
@testable import NenpiCore

struct UsageCacheTests {
  private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

  private func tempURL() -> URL {
    FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
      .appendingPathComponent("cache.json")
  }

  private func sampleSnapshot(
    _ provider: ProviderID,
    now: Date,
    windows: [UsageWindow]
  ) -> ProviderSnapshot {
    ProviderSnapshot(
      provider: provider,
      planName: "GOAT",
      accountName: "mojoaar",
      windows: windows,
      updatedAt: now
    )
  }

  @Test func roundTripSaveAndLoad() throws {
    let url = tempURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let cache = UsageCache(fileURL: url)
    let windows = [
      UsageWindow(
        id: .fiveHour,
        value: .money(
          used: Money(amount: Decimal(string: "14.1937833337")!, currency: "USD"),
          cap: Money(amount: 14, currency: "USD"),
          remaining: nil
        ),
        resetAt: t0.addingTimeInterval(3600),
        isLimited: true
      ),
      UsageWindow(id: .weekly, value: .percent(99), resetAt: t0.addingTimeInterval(7200), isLimited: false),
      UsageWindow(
        id: .monthly,
        value: .remainingCredits(Money(amount: Decimal(string: "55.8062166663")!, currency: "USD")),
        resetAt: nil,
        isLimited: false
      )
    ]
    let snapshot = sampleSnapshot(.commandCode, now: t0, windows: windows)
    cache.save([.commandCode: snapshot])
    #expect(cache.load() == [.commandCode: snapshot])
  }

  @Test func corruptOrMissingFileLoadsEmpty() throws {
    let url = tempURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let cache = UsageCache(fileURL: url)
    #expect(cache.load().isEmpty)
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("not json".utf8).write(to: url)
    #expect(cache.load().isEmpty)
  }

  @Test @MainActor func storeLoadsCacheOnlyForEnabledProviders() {
    let clock = MutableClock(t0.addingTimeInterval(3600))
    let url = tempURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let cache = UsageCache(fileURL: url)
    let old = snapshot(.commandCode, now: t0, windows: [
      UsageWindow(id: .rolling, value: .percent(10), resetAt: nil, isLimited: false)
    ])
    cache.save([.commandCode: old, .openCodeGo: snapshot(.openCodeGo, now: t0)])

    let store = UsageStore(
      providers: [],
      credentials: FakeCredentialResolver(),
      enabled: [.commandCode],
      cache: cache,
      now: { clock.now }
    )
    #expect(store.cards.map(\.provider) == [.commandCode])
    #expect(store.cards.first?.snapshot == old)
    #expect(store.cards.first?.state == .loading)
    #expect(store.lastUpdated == t0)

    let freshClock = MutableClock(t0.addingTimeInterval(30))
    let freshStore = UsageStore(
      providers: [],
      credentials: FakeCredentialResolver(),
      enabled: [.commandCode],
      cache: cache,
      now: { freshClock.now }
    )
    #expect(freshStore.cards.first?.state == .ok)
  }

  @Test @MainActor func storePersistsSnapshotsAndClearsRemovedProviders() async {
    let clock = MutableClock(t0)
    let url = tempURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let cache = UsageCache(fileURL: url)
    let cc = FakeUsageProvider(id: .commandCode, result: .success(snapshot(.commandCode, now: t0, windows: [
      UsageWindow(id: .rolling, value: .percent(10), resetAt: nil, isLimited: false)
    ])))
    let oc = FakeUsageProvider(id: .openCodeGo, result: .success(snapshot(.openCodeGo, now: t0)))
    let store = UsageStore(
      providers: [cc, oc],
      credentials: FakeCredentialResolver(),
      enabled: [.commandCode, .openCodeGo],
      cache: cache,
      now: { clock.now }
    )
    await store.refreshAll()
    #expect(Set(cache.load().keys) == Set([.commandCode, .openCodeGo]))

    await store.setEnabled([.commandCode])
    #expect(Set(cache.load().keys) == Set([.commandCode]))

    let resolver = FakeCredentialResolver()
    resolver.credentials[.commandCode] = nil
    let clearingStore = UsageStore(
      providers: [cc],
      credentials: resolver,
      enabled: [.commandCode],
      cache: cache,
      now: { clock.now }
    )
    await clearingStore.refreshAll()
    #expect(cache.load().isEmpty)
  }
}
