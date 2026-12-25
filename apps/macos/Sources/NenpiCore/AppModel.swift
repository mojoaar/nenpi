import Foundation
import Observation

@MainActor @Observable public final class AppModel {
  public let store: UsageStore
  public private(set) var language: AppLanguage
  public private(set) var localization: Localization
  public private(set) var enabledProviders: Set<ProviderID>
  public private(set) var displayStyle: DisplayStyle
  public private(set) var showExtraCredits: Bool
  public private(set) var showCountdownForecast: Bool
  public private(set) var openCodePlan: OpenCodePlan
  public private(set) var limitNotificationsEnabled: Bool
  public private(set) var showCommandCodeDollars: Bool
  public private(set) var credentialRevision = 0
  public private(set) var credentialSources: [ProviderID: CredentialSource] = [:]
  public private(set) var organizationIDs: [ProviderID: String] = [:]

  private let preferences: AppPreferences
  private let keychain: any KeychainClient
  private let resolver: any CredentialResolver
  private let localeDirectory: URL
  private let preferredLanguages: [String]
  private let widgetFileStore: WidgetSharedFileStore?

  public var onWidgetSettingsChanged: (() -> Void)?

  public convenience init(
    defaults: UserDefaults = .standard,
    keychain: any KeychainClient = SystemKeychain(),
    localeDirectory: URL,
    now: @escaping () -> Date = Date.init
  ) {
    let resolver = SystemCredentialResolver(keychain: keychain)
    let widgetFileStore = WidgetSharedFileStore()
    let cache = UsageCache.defaultFileURL().map(UsageCache.init(fileURL:))
    let history = UsageHistoryStore.defaultFileURL().map(UsageHistoryStore.init(fileURL:))
    self.init(
      defaults: defaults,
      keychain: keychain,
      resolver: resolver,
      providers: [
        CommandCodeProvider(client: URLSessionHTTPClient()),
        OpenCodeProvider(client: URLSessionHTTPClient()),
        DeepSeekProvider(client: URLSessionHTTPClient())
      ],
      localeDirectory: localeDirectory,
      now: now,
      preferredLanguages: Locale.preferredLanguages,
      cache: cache,
      history: history,
      widgetFileStore: widgetFileStore
    )
  }

  init(
    defaults: UserDefaults,
    keychain: any KeychainClient,
    resolver: any CredentialResolver,
    providers: [any UsageProvider],
    localeDirectory: URL,
    now: @escaping () -> Date,
    preferredLanguages: [String],
    cache: UsageCache? = nil,
    history: UsageHistoryStore? = nil,
    widgetFileStore: WidgetSharedFileStore? = nil
  ) {
    let preferences = AppPreferences(defaults: defaults)
    let language = preferences.language
    let enabled = preferences.enabledProviders
    self.preferences = preferences
    self.keychain = keychain
    self.resolver = resolver
    self.localeDirectory = localeDirectory
    self.preferredLanguages = preferredLanguages
    self.widgetFileStore = widgetFileStore
    self.language = language
    self.enabledProviders = enabled
    self.displayStyle = preferences.displayStyle
    self.showExtraCredits = preferences.showExtraCredits
    self.showCountdownForecast = preferences.showCountdownForecast
    self.openCodePlan = preferences.openCodePlan
    self.limitNotificationsEnabled = preferences.limitNotificationsEnabled
    self.showCommandCodeDollars = preferences.showCommandCodeDollars
    self.localization = Self.loadLocalization(
      language: language,
      preferred: preferredLanguages,
      directory: localeDirectory
    )
    self.store = UsageStore(
      providers: providers,
      credentials: resolver,
      enabled: enabled,
      cache: cache,
      history: history,
      now: now
    )
    syncWidgetSettings()
    reloadCredentialSources()
  }

  public func setLanguage(_ language: AppLanguage) {
    preferences.setLanguage(language)
    self.language = language
    localization = Self.loadLocalization(
      language: language,
      preferred: preferredLanguages,
      directory: localeDirectory
    )
    syncWidgetSettings()
  }

  public func setDisplayStyle(_ style: DisplayStyle) {
    preferences.setDisplayStyle(style)
    displayStyle = style
  }

  public func setShowExtraCredits(_ value: Bool) {
    preferences.setShowExtraCredits(value)
    showExtraCredits = value
    syncWidgetSettings()
  }

  public func setShowCountdownForecast(_ value: Bool) {
    preferences.setShowCountdownForecast(value)
    showCountdownForecast = value
    syncWidgetSettings()
  }

  public func setOpenCodePlan(_ plan: OpenCodePlan) {
    preferences.setOpenCodePlan(plan)
    openCodePlan = plan
    syncWidgetSettings()
  }

  public func setLimitNotificationsEnabled(_ value: Bool) {
    preferences.setLimitNotificationsEnabled(value)
    limitNotificationsEnabled = value
  }

  public func setShowCommandCodeDollars(_ value: Bool) {
    preferences.setShowCommandCodeDollars(value)
    showCommandCodeDollars = value
    syncWidgetSettings()
  }

  public func setEnabled(_ provider: ProviderID, _ enabled: Bool) {
    preferences.setEnabled(provider, enabled)
    if enabled {
      enabledProviders.insert(provider)
    } else {
      enabledProviders.remove(provider)
    }
    syncWidgetSettings()
    let providers = enabledProviders
    Task { await store.setEnabled(providers) }
  }

  @discardableResult
  public func saveKey(_ raw: String, for provider: ProviderID) -> Bool {
    let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !key.isEmpty else { return false }
    guard keychain.save(key, service: SystemCredentialResolver.service, account: account(for: provider)) else {
      return false
    }
    credentialRevision += 1
    reloadCredentialSources()
    onWidgetSettingsChanged?()
    refreshIfEnabled(provider)
    return true
  }

  public func removeKey(for provider: ProviderID) {
    keychain.delete(service: SystemCredentialResolver.service, account: account(for: provider))
    if provider == .openCodeGo {
      keychain.delete(service: SystemCredentialResolver.service, account: KeychainAccount.openCodeOrgID)
    }
    store.clearHistory(for: provider)
    credentialRevision += 1
    reloadCredentialSources()
    onWidgetSettingsChanged?()
    refreshIfEnabled(provider)
  }

  @discardableResult
  public func saveOrganizationID(_ raw: String, for provider: ProviderID) -> Bool {
    guard provider == .openCodeGo else { return false }
    let service = SystemCredentialResolver.service
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty {
      keychain.delete(service: service, account: KeychainAccount.openCodeOrgID)
    } else {
      guard keychain.save(trimmed, service: service, account: KeychainAccount.openCodeOrgID) else {
        return false
      }
    }
    credentialRevision += 1
    reloadCredentialSources()
    onWidgetSettingsChanged?()
    refreshIfEnabled(provider)
    return true
  }

  public func credentialSource(for provider: ProviderID) -> CredentialSource? {
    credentialSources[provider]
  }

  public func fetchCommandCodeSummary(since: Date?) async -> CommandCodeUsageSummary? {
    let resolved = resolver.resolve(.commandCode)
    guard let apiKey = resolved.providerCredentials?.apiKey else { return nil }
    let orgID = store.cards.first(where: { $0.provider == .commandCode })?.snapshot?.details?.accountOrgID ?? resolved.orgID
    return try? await CommandCodeUsageSummaryClient(client: URLSessionHTTPClient())
      .fetch(apiKey: apiKey, orgID: orgID, since: since)
  }

  public func fetchOpenCodeUsageHistory(range: OpenCodeUsageRange) async -> Result<OpenCodeUsageExport, OpenCodeUsageHistoryError> {
    guard let apiKey = resolver.resolve(.openCodeGo).providerCredentials?.apiKey else {
      return .failure(.missingCredentials)
    }
    do {
      let export = try await OpenCodeUsageHistoryClient(client: URLSessionHTTPClient()).fetch(apiKey: apiKey, range: range)
      return .success(export)
    } catch let error as OpenCodeUsageHistoryError {
      return .failure(error)
    } catch {
      return .failure(.unavailable)
    }
  }

  public func organizationID(for provider: ProviderID) -> String? {
    organizationIDs[provider]
  }

  public func reloadCredentialSources() {
    var sources: [ProviderID: CredentialSource] = [:]
    for id in ProviderID.allCases {
      if let source = resolver.resolve(id).source {
        sources[id] = source
      }
    }
    credentialSources = sources

    var orgIDs: [ProviderID: String] = [:]
    if case .found(let raw) = keychain.read(
      service: SystemCredentialResolver.service,
      account: KeychainAccount.openCodeOrgID
    ) {
      let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
      if !trimmed.isEmpty { orgIDs[.openCodeGo] = trimmed }
    }
    organizationIDs = orgIDs
  }

  private func account(for provider: ProviderID) -> String {
    switch provider {
    case .commandCode: return KeychainAccount.commandCode
    case .openCodeGo: return KeychainAccount.openCodeGo
    case .deepSeek: return KeychainAccount.deepSeek
    }
  }

  private func refreshIfEnabled(_ provider: ProviderID) {
    guard enabledProviders.contains(provider) else { return }
    Task { await store.refresh(provider) }
  }

  private func currentWidgetSettings() -> WidgetSharedSettings {
    WidgetSharedSettings(
      language: language.rawValue,
      enabledProviders: ProviderID.allCases.filter { enabledProviders.contains($0) },
      showExtraCredits: showExtraCredits,
      showCountdownForecast: showCountdownForecast,
      openCodePlan: openCodePlan,
      showCommandCodeDollars: showCommandCodeDollars
    )
  }

  public func publishWidgetState() {
    guard let widgetFileStore else { return }
    let cards = store.cards
    var forecasts: [ProviderID: [WindowID: UsageForecast]] = [:]
    for card in cards {
      forecasts[card.provider] = store.forecast(for: card.provider)
    }
    let state = WidgetPublishedState(
      settings: currentWidgetSettings(),
      cards: cards,
      forecasts: forecasts
    )
    _ = widgetFileStore.save(state)
  }

  private func syncWidgetSettings() {
    publishWidgetState()
    onWidgetSettingsChanged?()
  }

  private static func loadLocalization(
    language: AppLanguage,
    preferred: [String],
    directory: URL
  ) -> Localization {
    do {
      return try Localization.load(language: language, preferred: preferred, directory: directory)
    } catch {
      return Localization(table: [:], languageCode: "en")
    }
  }
}
