import Foundation

struct AppPreferences {
  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  var enabledProviders: Set<ProviderID> {
    Set(ProviderID.allCases.filter { provider in
      defaults.object(forKey: enabledKey(provider)) as? Bool ?? (provider != .deepSeek)
    })
  }

  var language: AppLanguage {
    defaults.string(forKey: "language").flatMap(AppLanguage.init(rawValue:)) ?? .system
  }

  var displayStyle: DisplayStyle {
    defaults.string(forKey: "displayStyle").flatMap(DisplayStyle.init(rawValue:)) ?? .cards
  }

  var showExtraCredits: Bool {
    defaults.object(forKey: "showExtraCredits") as? Bool ?? true
  }

  var showCountdownForecast: Bool {
    defaults.object(forKey: "showCountdownForecast") as? Bool ?? true
  }

  var openCodePlan: OpenCodePlan {
    defaults.string(forKey: "openCodePlan").flatMap(OpenCodePlan.init(rawValue:)) ?? .auto
  }

  var limitNotificationsEnabled: Bool {
    defaults.object(forKey: "limitNotificationsEnabled") as? Bool ?? false
  }

  var showCommandCodeDollars: Bool {
    defaults.object(forKey: "showCommandCodeDollars") as? Bool ?? true
  }

  func setEnabled(_ provider: ProviderID, _ enabled: Bool) {
    defaults.set(enabled, forKey: enabledKey(provider))
  }

  func setLanguage(_ language: AppLanguage) {
    defaults.set(language.rawValue, forKey: "language")
  }

  func setDisplayStyle(_ style: DisplayStyle) {
    defaults.set(style.rawValue, forKey: "displayStyle")
  }

  func setShowExtraCredits(_ value: Bool) {
    defaults.set(value, forKey: "showExtraCredits")
  }

  func setShowCountdownForecast(_ value: Bool) {
    defaults.set(value, forKey: "showCountdownForecast")
  }

  func setOpenCodePlan(_ plan: OpenCodePlan) {
    defaults.set(plan.rawValue, forKey: "openCodePlan")
  }

  func setLimitNotificationsEnabled(_ value: Bool) {
    defaults.set(value, forKey: "limitNotificationsEnabled")
  }

  func setShowCommandCodeDollars(_ value: Bool) {
    defaults.set(value, forKey: "showCommandCodeDollars")
  }

  private func enabledKey(_ provider: ProviderID) -> String {
    "providers.\(provider.rawValue).enabled"
  }
}
