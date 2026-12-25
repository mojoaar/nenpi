import Foundation

public struct WidgetSharedSettings: Codable, Equatable, Sendable {
  public static let schemaVersion = 1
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


public struct WidgetPublishedCard: Codable, Equatable, Sendable {
  public let provider: ProviderID
  public let snapshot: ProviderSnapshot?
  public let stateKind: String
  public let errorKey: String?
  public let lastSuccess: Date?
  public let forecasts: [WindowID: UsageForecast]

  public init(card: ProviderCardState, forecasts: [WindowID: UsageForecast] = [:]) {
    provider = card.provider
    snapshot = card.snapshot
    self.forecasts = forecasts
    switch card.state {
    case .loading:
      stateKind = "loading"
      errorKey = nil
      lastSuccess = nil
    case .ok:
      stateKind = "ok"
      errorKey = nil
      lastSuccess = nil
    case .stale(let key, let last):
      stateKind = "stale"
      errorKey = key
      lastSuccess = last
    case .missingCredentials:
      stateKind = "missingCredentials"
      errorKey = nil
      lastSuccess = nil
    case .failed(let key):
      stateKind = "failed"
      errorKey = key
      lastSuccess = nil
    }
  }

  public var card: ProviderCardState {
    let state: SnapshotState
    switch stateKind {
    case "loading":
      state = .loading
    case "ok":
      state = .ok
    case "stale":
      state = .stale(
        errorKey: errorKey ?? "state.stale",
        lastSuccess: lastSuccess ?? snapshot?.updatedAt ?? Date.distantPast
      )
    case "missingCredentials":
      state = .missingCredentials
    default:
      state = .failed(errorKey: errorKey ?? "error.unknown")
    }
    return ProviderCardState(provider: provider, snapshot: snapshot, state: state)
  }
}

public struct WidgetPublishedState: Codable, Equatable, Sendable {
  public static let schemaVersion = 2
  public let version: Int
  public let settings: WidgetSharedSettings
  public let cards: [WidgetPublishedCard]

  public init(
    settings: WidgetSharedSettings,
    cards: [ProviderCardState],
    forecasts: [ProviderID: [WindowID: UsageForecast]] = [:]
  ) {
    version = Self.schemaVersion
    self.settings = settings
    self.cards = cards.map { WidgetPublishedCard(card: $0, forecasts: forecasts[$0.provider] ?? [:]) }
  }
}

public struct WidgetSharedFileStore: Sendable {
  public static let defaultDirectory = URL(fileURLWithPath: "/Users/Shared/Nenpi", isDirectory: true)
  public static let stateFileName = "widget-state.json"
  public let directory: URL

  public init(directory: URL = WidgetSharedFileStore.defaultDirectory) {
    self.directory = directory
  }

  public var stateURL: URL {
    directory.appendingPathComponent(Self.stateFileName)
  }

  public func save(_ state: WidgetPublishedState) -> Bool {
    let fileManager = FileManager.default
    do {
      if !fileManager.fileExists(atPath: directory.path) {
        try fileManager.createDirectory(
          at: directory,
          withIntermediateDirectories: true,
          attributes: [.posixPermissions: 0o700]
        )
      }
      let data = try JSONEncoder().encode(state)
      try data.write(to: stateURL, options: .atomic)
      return true
    } catch {
      return false
    }
  }

  public func load() -> WidgetPublishedState? {
    guard
      let data = try? Data(contentsOf: stateURL),
      let state = try? JSONDecoder().decode(WidgetPublishedState.self, from: data),
      state.version == WidgetPublishedState.schemaVersion
    else { return nil }
    return state
  }
}
