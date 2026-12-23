import Foundation

struct AppPreferences {
  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  var enabledProviders: Set<ProviderID> {
    Set(ProviderID.allCases.filter { provider in
      defaults.object(forKey: enabledKey(provider)) as? Bool ?? true
    })
  }

  var language: AppLanguage {
    defaults.string(forKey: "language").flatMap(AppLanguage.init(rawValue:)) ?? .system
  }

  func setEnabled(_ provider: ProviderID, _ enabled: Bool) {
    defaults.set(enabled, forKey: enabledKey(provider))
  }

  func setLanguage(_ language: AppLanguage) {
    defaults.set(language.rawValue, forKey: "language")
  }

  private func enabledKey(_ provider: ProviderID) -> String {
    "providers.\(provider.rawValue).enabled"
  }
}
