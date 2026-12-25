import Foundation

public struct WidgetSharedSettings: Codable, Equatable, Sendable {
  public static let schemaVersion = 1
  public static let keychainService = "dev.mojoaar.nenpi.widget-shared"
  public static let keychainAccount = "settings"

  public var version: Int
  public var language: String
  public var enabledProviders: [ProviderID]
  public var showExtraCredits: Bool
  public var showCountdownForecast: Bool
  public var openCodePlan: OpenCodePlan
  public var showCommandCodeDollars: Bool

  public init(
    version: Int = WidgetSharedSettings.schemaVersion,
    language: String = AppLanguage.system.rawValue,
    enabledProviders: [ProviderID] = [.commandCode, .openCodeGo],
    showExtraCredits: Bool = true,
    showCountdownForecast: Bool = true,
    openCodePlan: OpenCodePlan = .auto,
    showCommandCodeDollars: Bool = true
  ) {
    self.version = version
    self.language = language
    self.enabledProviders = enabledProviders
    self.showExtraCredits = showExtraCredits
    self.showCountdownForecast = showCountdownForecast
    self.openCodePlan = openCodePlan
    self.showCommandCodeDollars = showCommandCodeDollars
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    version = (try? container.decode(Int.self, forKey: .version)) ?? Self.schemaVersion
    language = (try? container.decode(String.self, forKey: .language)) ?? AppLanguage.system.rawValue
    enabledProviders = (try? container.decode([ProviderID].self, forKey: .enabledProviders)) ?? [.commandCode, .openCodeGo]
    showExtraCredits = (try? container.decode(Bool.self, forKey: .showExtraCredits)) ?? true
    showCountdownForecast = (try? container.decode(Bool.self, forKey: .showCountdownForecast)) ?? true
    openCodePlan = (try? container.decode(OpenCodePlan.self, forKey: .openCodePlan)) ?? .auto
    showCommandCodeDollars = (try? container.decode(Bool.self, forKey: .showCommandCodeDollars)) ?? true
  }

  public var enabledSet: Set<ProviderID> {
    Set(enabledProviders)
  }

  public var languageSetting: AppLanguage {
    AppLanguage(rawValue: language) ?? .system
  }

  public static func load(keychain: any KeychainClient = SystemKeychain()) -> WidgetSharedSettings {
    guard case .found(let raw) = keychain.read(service: keychainService, account: keychainAccount),
      let data = raw.data(using: .utf8),
      let decoded = try? JSONDecoder().decode(WidgetSharedSettings.self, from: data),
      decoded.version == schemaVersion
    else {
      return WidgetSharedSettings()
    }
    return decoded
  }

  @discardableResult
    public func save(keychain: any KeychainClient = SystemKeychain()) -> Bool {
    guard let data = try? JSONEncoder().encode(self),
      let raw = String(data: data, encoding: .utf8)
    else { return false }
    if case .found(let existingRaw) = keychain.read(
      service: Self.keychainService,
      account: Self.keychainAccount
    ),
      let existingData = existingRaw.data(using: .utf8),
      let existing = try? JSONDecoder().decode(WidgetSharedSettings.self, from: existingData),
      existing.version == Self.schemaVersion,
      existing == self
    {
      return true
    }
    return keychain.save(raw, service: Self.keychainService, account: Self.keychainAccount)
  }
}

struct WidgetCredentialMirror: Codable, Equatable, Sendable {
  static let schemaVersion = 1

  let version: Int
  let apiKey: String
  let orgID: String?

  init(apiKey: String, orgID: String? = nil) {
    version = Self.schemaVersion
    self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    let trimmedOrg = orgID?.trimmingCharacters(in: .whitespacesAndNewlines)
    self.orgID = trimmedOrg?.isEmpty == false ? trimmedOrg : nil
  }

  private enum CodingKeys: String, CodingKey {
    case version, apiKey, orgID
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    version = try container.decodeIfPresent(Int.self, forKey: .version) ?? Self.schemaVersion
    apiKey = try container.decode(String.self, forKey: .apiKey)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    let decodedOrg = try container.decodeIfPresent(String.self, forKey: .orgID)
    let trimmedOrg = decodedOrg?.trimmingCharacters(in: .whitespacesAndNewlines)
    orgID = trimmedOrg?.isEmpty == false ? trimmedOrg : nil
  }
}

enum WidgetCredentialMirrorStore {
  static func account(for provider: ProviderID) -> String {
    "credential.\(provider.rawValue)"
  }

    static func save(
    _ mirror: WidgetCredentialMirror,
    for provider: ProviderID,
    keychain: any KeychainClient = SystemKeychain()
  ) -> Bool {
    guard !mirror.apiKey.isEmpty,
      let data = try? JSONEncoder().encode(mirror),
      let raw = String(data: data, encoding: .utf8)
    else { return false }
    if let existing = load(for: provider, keychain: keychain), existing == mirror {
      return true
    }
    return keychain.save(
      raw,
      service: WidgetSharedSettings.keychainService,
      account: account(for: provider)
    )
  }

  static func load(
    for provider: ProviderID,
    keychain: any KeychainClient = SystemKeychain()
  ) -> WidgetCredentialMirror? {
    guard case .found(let raw) = keychain.read(
      service: WidgetSharedSettings.keychainService,
      account: account(for: provider)
    ),
      let data = raw.data(using: .utf8),
      let mirror = try? JSONDecoder().decode(WidgetCredentialMirror.self, from: data),
      mirror.version == WidgetCredentialMirror.schemaVersion,
      !mirror.apiKey.isEmpty
    else { return nil }
    return mirror
  }

    static func clear(
    for provider: ProviderID,
    keychain: any KeychainClient = SystemKeychain()
  ) {
    guard case .found = keychain.read(
      service: WidgetSharedSettings.keychainService,
      account: account(for: provider)
    ) else { return }
    keychain.delete(
      service: WidgetSharedSettings.keychainService,
      account: account(for: provider)
    )
  }
}

struct WidgetCredentialMirroringResolver: CredentialResolver {
  let base: any CredentialResolver
  let keychain: any KeychainClient

  init(base: any CredentialResolver, keychain: any KeychainClient = SystemKeychain()) {
    self.base = base
    self.keychain = keychain
  }

  func resolve(_ provider: ProviderID) -> ResolvedCredentials {
    let resolved = base.resolve(provider)
    if let apiKey = resolved.apiKey, resolved.source == .environment || resolved.source == .authFile {
      _ = WidgetCredentialMirrorStore.save(
        WidgetCredentialMirror(apiKey: apiKey, orgID: resolved.orgID),
        for: provider,
        keychain: keychain
      )
    } else {
      WidgetCredentialMirrorStore.clear(for: provider, keychain: keychain)
    }
    return resolved
  }
}

struct KeychainOnlyCredentialResolver: CredentialResolver {
  let keychain: any KeychainClient

  func resolve(_ provider: ProviderID) -> ResolvedCredentials {
    let account: String
    switch provider {
    case .commandCode: account = KeychainAccount.commandCode
    case .openCodeGo: account = KeychainAccount.openCodeGo
    case .deepSeek: account = KeychainAccount.deepSeek
    }
    let result = keychain.read(service: SystemCredentialResolver.service, account: account)
    if case .found(let raw) = result {
      let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
      if !key.isEmpty {
        var orgID: String?
        if provider == .openCodeGo {
          orgID = primaryOpenCodeOrgID()
        }
        return ResolvedCredentials(apiKey: key, source: .keychain, orgID: orgID, keychainDenied: false)
      }
    }
    if let mirror = WidgetCredentialMirrorStore.load(for: provider, keychain: keychain) {
      var orgID = mirror.orgID
      if provider == .openCodeGo, let primaryOrgID = primaryOpenCodeOrgID() {
        orgID = primaryOrgID
      }
      return ResolvedCredentials(
        apiKey: mirror.apiKey,
        source: .keychain,
        orgID: orgID,
        keychainDenied: false
      )
    }
    return ResolvedCredentials(
      apiKey: nil,
      source: nil,
      orgID: nil,
      keychainDenied: result == .denied
    )
  }

  private func primaryOpenCodeOrgID() -> String? {
    guard case .found(let raw) = keychain.read(
      service: SystemCredentialResolver.service,
      account: KeychainAccount.openCodeOrgID
    ) else { return nil }
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }
}

@MainActor
public enum WidgetUsageFactory {
  public static func makeStore(
    enabled: Set<ProviderID>,
    cacheFileURL: URL?,
    keychain: any KeychainClient = SystemKeychain(),
    now: @escaping () -> Date = Date.init
  ) -> UsageStore {
    let providers: [any UsageProvider] = [
      CommandCodeProvider(client: URLSessionHTTPClient()),
      OpenCodeProvider(client: URLSessionHTTPClient()),
      DeepSeekProvider(client: URLSessionHTTPClient())
    ]
    return UsageStore(
      providers: providers,
      credentials: KeychainOnlyCredentialResolver(keychain: keychain),
      enabled: enabled,
      cache: cacheFileURL.map(UsageCache.init(fileURL:)),
      history: nil,
      now: now
    )
  }
}

public enum WidgetCacheLocation {
  public static func defaultFileURL() -> URL? {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
      .appendingPathComponent("NenpiWidget", isDirectory: true)
      .appendingPathComponent("cache.json", isDirectory: false)
  }

  public static func save(
    snapshots: [ProviderID: ProviderSnapshot],
    to url: URL?
  ) {
    guard let url else { return }
    UsageCache(fileURL: url).save(snapshots)
  }
}

public enum WidgetCachedSnapshotPreserver {
  public static func preserve(
    previous: [ProviderCardState],
    current: [ProviderCardState]
  ) -> [ProviderCardState] {
    let oldSnapshots = Dictionary(
      uniqueKeysWithValues: previous.compactMap { card in card.snapshot.map { (card.provider, $0) } }
    )
    return current.map { card in
      guard card.snapshot == nil, let old = oldSnapshots[card.provider] else { return card }
      let key: String
      switch card.state {
      case .missingCredentials: key = "state.missingKey"
      case .failed(let errorKey): key = errorKey
      case .stale(let errorKey, _): key = errorKey
      case .loading, .ok: return card
      }
      return ProviderCardState(
        provider: card.provider,
        snapshot: old,
        state: .stale(errorKey: key, lastSuccess: old.updatedAt)
      )
    }
  }
}

public enum WidgetProviderChooser {
  public static func selectedCard(
    from cards: [ProviderCardState],
    selection: ProviderID?
  ) -> ProviderCardState? {
    if let selection {
      return cards.first { $0.provider == selection }
    }
    guard var best = cards.first else { return nil }
    for card in cards.dropFirst() {
      let candidate = urgency(card)
      let current = urgency(best)
      if candidate.level != current.level {
        if candidate.level > current.level { best = card }
      } else if candidate.fraction > current.fraction {
        best = card
      }
    }
    return best
  }

  private static func urgency(_ card: ProviderCardState) -> (level: Int, fraction: Double) {
    guard let snapshot = card.snapshot else { return (0, -1) }
    let level = snapshot.windows.map { window in
      switch window.level {
      case .normal: return 0
      case .warning: return 1
      case .reached: return 2
      }
    }.max() ?? 0
    let fraction = snapshot.windows.compactMap { $0.barFraction }.max() ?? -1
    return (level, fraction)
  }
}
