import Foundation
import Observation

@MainActor @Observable public final class UsageStore {
  private let providersByID: [ProviderID: any UsageProvider]
  private let credentials: any CredentialResolver
  private let now: () -> Date
  private let cache: UsageCache?
  private let history: UsageHistoryStore?

  public private(set) var cards: [ProviderCardState]
  public private(set) var lastUpdated: Date?
  public private(set) var lastAttemptAt: Date?
  public private(set) var enabled: Set<ProviderID>
  private var requestGeneration: [ProviderID: Int] = [:]
  private var previousSnapshots: [ProviderID: ProviderSnapshot]
  private var activeRefreshes = 0
  public var onSnapshotUpdated: ((ProviderID, ProviderSnapshot) -> Void)?

  public var isRefreshing: Bool { activeRefreshes > 0 }

  init(
    providers: [any UsageProvider],
    credentials: any CredentialResolver,
    enabled: Set<ProviderID>,
    cache: UsageCache? = nil,
    history: UsageHistoryStore? = nil,
    now: @escaping () -> Date = Date.init
  ) {
    self.providersByID = Dictionary(uniqueKeysWithValues: providers.map { ($0.id, $0) })
    self.credentials = credentials
    self.now = now
    self.cache = cache
    self.history = history
    self.enabled = enabled
    let contents = cache?.loadContents() ?? UsageCache.Contents(snapshots: [:], previous: [:])
    let cached = contents.snapshots
    self.previousSnapshots = contents.previous
    let current = now()
    let loaded = ProviderID.allCases
      .filter { enabled.contains($0) }
      .map { id -> ProviderCardState in
        guard let snapshot = cached[id] else {
          return ProviderCardState(provider: id, snapshot: nil, state: .loading)
        }
        let fresh = current.timeIntervalSince(snapshot.updatedAt) < 60
        return ProviderCardState(provider: id, snapshot: snapshot, state: fresh ? .ok : .loading)
      }
    self.cards = loaded
    self.lastUpdated = loaded.compactMap { $0.snapshot?.updatedAt }.max()
    self.lastAttemptAt = nil
  }

  public var summary: UsageSummary {
    UsageSummary.make(cards: cards)
  }

  public func forecast(for provider: ProviderID) -> [WindowID: UsageForecast] {
    guard let current = cards.first(where: { $0.provider == provider })?.snapshot else { return [:] }
    return UsageForecastCalculator.forecasts(current: current, previous: previousSnapshots[provider])
  }

  public func dailySpend(
    for provider: ProviderID,
    since: Date,
    calendar: Calendar = .current
  ) -> [DailyUsageSpend] {
    history?.dailySpend(for: provider, since: since, calendar: calendar) ?? []
  }

  public func clearHistory(for provider: ProviderID) {
    history?.clear(provider: provider)
  }

  public func refreshAll() async {
    lastAttemptAt = now()
    activeRefreshes += 1
    defer { activeRefreshes -= 1 }
    let ids = ProviderID.allCases.filter { enabled.contains($0) }
    await withTaskGroup(of: Void.self) { group in
      for id in ids {
        group.addTask { await self.refresh(id) }
      }
    }
    persistCache()
  }

  public func refresh(_ id: ProviderID) async {
    guard enabled.contains(id), let index = cards.firstIndex(where: { $0.provider == id }) else {
      return
    }
    activeRefreshes += 1
    defer { activeRefreshes -= 1 }
    let generation = (requestGeneration[id] ?? 0) + 1
    requestGeneration[id] = generation
    let resolved = credentials.resolve(id)
    guard let providerCredentials = resolved.providerCredentials else {
      if resolved.keychainDenied {
        let errorKey = ProviderError.keychainDenied.messageKey
        if let old = cards[index].snapshot {
          cards[index].state = .stale(errorKey: errorKey, lastSuccess: old.updatedAt)
        } else {
          cards[index].state = .failed(errorKey: errorKey)
        }
      } else {
        cards[index].snapshot = nil
        cards[index].state = .missingCredentials
        previousSnapshots[id] = nil
      }
      recomputeLastUpdated()
      persistCache()
      return
    }
    guard let provider = providersByID[id] else {
      cards[index].state = .failed(errorKey: ProviderError.unknown.messageKey)
      recomputeLastUpdated()
      return
    }
    if cards[index].snapshot == nil {
      cards[index].state = .loading
    }

    do {
      let result = try await provider.fetch(credentials: providerCredentials, now: now())
      guard requestGeneration[id] == generation,
        let currentIndex = cards.firstIndex(where: { $0.provider == id })
      else { return }
      if let old = cards[currentIndex].snapshot, result.updatedAt > old.updatedAt {
        previousSnapshots[id] = old
      }
      cards[currentIndex].snapshot = result
      cards[currentIndex].state = .ok
      history?.record(snapshot: result)
      onSnapshotUpdated?(id, result)
    } catch {
      guard requestGeneration[id] == generation,
        let currentIndex = cards.firstIndex(where: { $0.provider == id })
      else { return }
      let errorKey = (error as? ProviderError)?.messageKey ?? ProviderError.unknown.messageKey
      if let old = cards[currentIndex].snapshot {
        cards[currentIndex].state = .stale(errorKey: errorKey, lastSuccess: old.updatedAt)
      } else {
        cards[currentIndex].state = .failed(errorKey: errorKey)
      }
    }
    recomputeLastUpdated()
    persistCache()
  }

  public func refreshIfStale(maxAge: TimeInterval = 60) async {
    let current = now()
    if hasExpiredWindowReset(at: current) {
      // Don't hammer a failing API on every open while the expired snapshot remains.
      let minimumRetryGap: TimeInterval = 5
      if let lastAttemptAt, current.timeIntervalSince(lastAttemptAt) < minimumRetryGap {
        return
      }
    } else {
      if let lastAttemptAt, current.timeIntervalSince(lastAttemptAt) < maxAge {
        return
      }
      if let lastUpdated, current.timeIntervalSince(lastUpdated) < maxAge {
        return
      }
    }
    await refreshAll()
  }

  private func hasExpiredWindowReset(at date: Date) -> Bool {
    cards.contains { card in
      card.snapshot?.windows.contains { window in
        guard let resetAt = window.resetAt else { return false }
        return resetAt <= date
      } ?? false
    }
  }

  public func setEnabled(_ enabled: Set<ProviderID>) async {
    self.enabled = enabled
    cards.removeAll { !enabled.contains($0.provider) }
    for id in ProviderID.allCases where !enabled.contains(id) {
      previousSnapshots[id] = nil
    }
    for id in ProviderID.allCases where enabled.contains(id) {
      if !cards.contains(where: { $0.provider == id }) {
        cards.append(ProviderCardState(provider: id, snapshot: nil, state: .loading))
      }
    }
    cards.sort { lhs, rhs in
      let left = ProviderID.allCases.firstIndex(of: lhs.provider) ?? 0
      let right = ProviderID.allCases.firstIndex(of: rhs.provider) ?? 0
      return left < right
    }
    recomputeLastUpdated()
    persistCache()
    await refreshAll()
  }

  private func recomputeLastUpdated() {
    lastUpdated = cards.compactMap { $0.snapshot?.updatedAt }.max()
  }

  private func persistCache() {
    guard let cache else { return }
    var snapshots: [ProviderID: ProviderSnapshot] = [:]
    for card in cards {
      if let snapshot = card.snapshot { snapshots[card.provider] = snapshot }
    }
    var previous: [ProviderID: ProviderSnapshot] = [:]
    for id in snapshots.keys {
      if let snapshot = previousSnapshots[id] { previous[id] = snapshot }
    }
    cache.save(snapshots, previous: previous)
  }
}
