import Foundation
@testable import NenpiCore

final class MutableClock: @unchecked Sendable {
  private let lock = NSLock()
  private var current: Date

  init(_ current: Date = Date(timeIntervalSince1970: 1_800_000_000)) {
    self.current = current
  }

  var now: Date {
    get { lock.lock(); defer { lock.unlock() }; return current }
    set { lock.lock(); defer { lock.unlock() }; current = newValue }
  }
}

final class FakeUsageProvider: UsageProvider, @unchecked Sendable {
  let id: ProviderID
  private let lock = NSLock()
  private var storedResult: Result<ProviderSnapshot, ProviderError>
  private var storedDelay: TimeInterval = 0
  private var storedCalls: [Date] = []

  init(id: ProviderID, result: Result<ProviderSnapshot, ProviderError>) {
    self.id = id
    self.storedResult = result
  }

  var result: Result<ProviderSnapshot, ProviderError> {
    get { lock.lock(); defer { lock.unlock() }; return storedResult }
    set { lock.lock(); defer { lock.unlock() }; storedResult = newValue }
  }

  var delay: TimeInterval {
    get { lock.lock(); defer { lock.unlock() }; return storedDelay }
    set { lock.lock(); defer { lock.unlock() }; storedDelay = newValue }
  }

  var calls: [Date] {
    lock.lock(); defer { lock.unlock() }
    return storedCalls
  }

  func fetch(credentials: ProviderCredentials, now: Date) async throws -> ProviderSnapshot {
    lock.lock()
    storedCalls.append(now)
    let delay = storedDelay
    let result = storedResult
    lock.unlock()

    if delay > 0 {
      try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
    }
    return try result.get()
  }
}

final class FakeCredentialResolver: CredentialResolver, @unchecked Sendable {
  private let lock = NSLock()
  private var storage: [ProviderID: ProviderCredentials] = [
    .commandCode: ProviderCredentials(apiKey: "cc-key", orgID: nil),
    .openCodeGo: ProviderCredentials(apiKey: "oc-key", orgID: nil)
  ]
  private var storedDenied: Set<ProviderID> = []
  private var resolveCount = 0

  var credentials: [ProviderID: ProviderCredentials] {
    get { lock.lock(); defer { lock.unlock() }; return storage }
    set { lock.lock(); defer { lock.unlock() }; storage = newValue }
  }

  var deniedProviders: Set<ProviderID> {
    get { lock.lock(); defer { lock.unlock() }; return storedDenied }
    set { lock.lock(); defer { lock.unlock() }; storedDenied = newValue }
  }

  var resolves: Int {
    lock.lock(); defer { lock.unlock() }; return resolveCount
  }

  func resolve(_ provider: ProviderID) -> ResolvedCredentials {
    lock.lock()
    resolveCount += 1
    let credentials = storage[provider]
    let denied = storedDenied.contains(provider)
    lock.unlock()
    if denied {
      return ResolvedCredentials(apiKey: nil, source: nil, orgID: nil, keychainDenied: true)
    }
    guard let credentials else {
      return ResolvedCredentials(apiKey: nil, source: nil, orgID: nil)
    }
    return ResolvedCredentials(apiKey: credentials.apiKey, source: .keychain, orgID: credentials.orgID)
  }
}

func snapshot(
  _ provider: ProviderID,
  now: Date,
  windows: [UsageWindow] = []
) -> ProviderSnapshot {
  ProviderSnapshot(
    provider: provider,
    planName: nil,
    accountName: nil,
    windows: windows,
    updatedAt: now
  )
}
