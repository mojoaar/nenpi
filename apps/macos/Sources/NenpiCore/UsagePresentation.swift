import Foundation
import SwiftUI

@MainActor
public struct UsagePresentation {
  public let localization: Localization
  public let formatters: Formatters
  public let moneyFormatter: MoneyFormatter
  public let now: Date
  public let showCountdownForecast: Bool
  public let showDollarAmounts: Bool
  public let forecasts: [WindowID: UsageForecast]

  public init(
    localization: Localization,
    formatters: Formatters,
    moneyFormatter: MoneyFormatter,
    now: Date,
    showCountdownForecast: Bool = true,
    showDollarAmounts: Bool = true,
    forecasts: [WindowID: UsageForecast] = [:]
  ) {
    self.localization = localization
    self.formatters = formatters
    self.moneyFormatter = moneyFormatter
    self.now = now
    self.showCountdownForecast = showCountdownForecast
    self.showDollarAmounts = showDollarAmounts
    self.forecasts = forecasts
  }

  public func label(_ window: UsageWindow) -> String {
    localization.t(window.id.labelKey)
  }

  public func plainValue(_ window: UsageWindow) -> String {
    switch window.value {
    case .money(let used, let cap, _):
      if !showDollarAmounts {
        guard cap != nil, let fraction = window.fraction, fraction.isFinite else { return "-" }
        return formatters.usagePercent(fraction * 100)
      }
      let usedText = moneyFormatter.string(from: used)
      if let cap {
        return localization.t("window.of", [usedText, moneyFormatter.string(from: cap)])
      }
      return usedText
    case .percent(let points):
      return formatters.usagePercent(points)
    case .remainingCredits(let remaining):
      if !showDollarAmounts { return "-" }
      return localization.t("window.left", [moneyFormatter.string(from: remaining)])
    }
  }

  public func styledValue(_ window: UsageWindow) -> Text {
    switch window.value {
    case .money(let used, let cap, _):
      if !showDollarAmounts {
        guard cap != nil, let fraction = window.fraction, fraction.isFinite else {
          return Text("-").fontWeight(.semibold)
        }
        return Text(formatters.usagePercent(fraction * 100)).fontWeight(.semibold)
      }
      let usedText = Text(moneyFormatter.string(from: used)).fontWeight(.semibold)
      if let cap {
        let suffix = localization.t("window.of", ["", moneyFormatter.string(from: cap)])
        return usedText + Text(suffix)
      }
      return usedText
    case .percent(let points):
      return Text(formatters.usagePercent(points)).fontWeight(.semibold)
    case .remainingCredits(let remaining):
      if !showDollarAmounts {
        return Text("-").fontWeight(.semibold)
      }
      return Text(localization.t("window.left", [moneyFormatter.string(from: remaining)]))
        .fontWeight(.semibold)
    }
  }

  public func footerPieces(
    _ window: UsageWindow,
    includeStatus: Bool = true,
    includePercent: Bool = true
  ) -> [String] {
    var pieces: [String] = []
    if includeStatus {
      switch window.level {
      case .reached:
        pieces.append(localization.t("window.limitReached"))
      case .warning:
        pieces.append(localization.t("window.almostAtLimit"))
      case .normal:
        break
      }
    }
    if showDollarAmounts, case .money(_, let cap, let remaining) = window.value {
      if includePercent, cap != nil, let fraction = window.fraction, fraction.isFinite {
        pieces.append(formatters.usagePercent(fraction * 100))
      }
      if let remaining {
        pieces.append(localization.t("window.left", [moneyFormatter.string(from: remaining)]))
      }
    }
    if let reset = resetText(window) {
      pieces.append(reset)
    }
    if let forecast = forecastText(window) {
      pieces.append(forecast)
    }
    return pieces
  }

  public func forecastText(_ window: UsageWindow) -> String? {
    guard showCountdownForecast, let forecast = forecasts[window.id] else { return nil }
    let seconds = forecast.projectedLimitAt.timeIntervalSince(now)
    guard seconds > 0 else { return nil }
    return localization.t("window.forecast", [durationText(seconds)])
  }

  public func footerText(
    _ window: UsageWindow,
    includeStatus: Bool = true,
    includePercent: Bool = true
  ) -> String {
    footerPieces(window, includeStatus: includeStatus, includePercent: includePercent)
      .joined(separator: " · ")
  }

  public func resetText(_ window: UsageWindow) -> String? {
    guard let resetAt = window.resetAt else { return nil }
    let base = localization.t("window.reset", [
      formatters.resetDate(resetAt, now: now)
    ])
    guard showCountdownForecast, resetAt > now else { return base }
    return "\(base) (\(localization.t("window.resetIn", [durationText(resetAt.timeIntervalSince(now))])))"
  }

  public func durationText(_ seconds: TimeInterval) -> String {
    Self.durationText(seconds, localization: localization)
  }

  nonisolated public static func durationText(_ seconds: TimeInterval, localization: Localization) -> String {
    let totalMinutes = max(1, Int(ceil(seconds / 60)))
    let days = totalMinutes / 1440
    let hours = (totalMinutes % 1440) / 60
    let minutes = totalMinutes % 60
    if days > 0 {
      return localization.t("duration.daysHours", [String(days), String(hours)])
    }
    if hours > 0 {
      return localization.t("duration.hoursMinutes", [String(hours), String(minutes)])
    }
    return localization.t("duration.minutes", [String(minutes)])
  }

  public func ringUnit(_ window: UsageWindow) -> String? {
    guard window.barFraction != nil else { return nil }
    switch window.value {
    case .money:
      return localization.t(showDollarAmounts ? "ring.ofCap" : "ring.used")
    case .percent, .remainingCredits:
      return localization.t("ring.used")
    }
  }

  public func footerColor(_ window: UsageWindow) -> Color {
    switch window.level {
    case .reached: return Color(nsColor: .systemRed)
    case .warning: return Color(nsColor: .systemOrange)
    case .normal: return Color(nsColor: .secondaryLabelColor)
    }
  }

  public func color(for level: UsageLevel) -> Color {
    switch level {
    case .reached: return Color(nsColor: .systemRed)
    case .warning: return Color(nsColor: .systemOrange)
    case .normal: return Color(nsColor: .systemGreen)
    }
  }

  public func percentText(_ window: UsageWindow) -> String? {
    guard showDollarAmounts,
      case .money(_, let cap, _) = window.value, cap != nil,
      let fraction = window.fraction, fraction.isFinite
    else { return nil }
    return formatters.usagePercent(fraction * 100)
  }

  public func ringValue(_ window: UsageWindow) -> String {
    if let fraction = window.fraction, fraction.isFinite {
      return formatters.usagePercent(fraction * 100)
    }
    switch window.value {
    case .money(let used, _, _):
      return showDollarAmounts ? moneyFormatter.string(from: used) : "-"
    case .remainingCredits(let remaining):
      return showDollarAmounts ? moneyFormatter.string(from: remaining) : "-"
    case .percent(let points):
      return formatters.usagePercent(points)
    }
  }

  public func ringDetail(_ window: UsageWindow) -> String? {
    guard showDollarAmounts else { return nil }
    switch window.value {
    case .money(let used, let cap, _):
      guard let cap else { return nil }
      return "\(moneyFormatter.string(from: used)) / \(moneyFormatter.string(from: cap))"
    case .remainingCredits:
      return nil
    case .percent:
      return nil
    }
  }

  public func accessibilityLabel(_ window: UsageWindow) -> String {
    [label(window), plainValue(window), footerPieces(window).joined(separator: ", ")]
      .filter { !$0.isEmpty }
      .joined(separator: ", ")
  }

  public func accessibilityValue(_ window: UsageWindow) -> String? {
    guard let fraction = window.barFraction else { return nil }
    return localization.t("accessibility.usageBar", [
      label(window),
      formatters.usagePercent(fraction * 100)
    ])
  }
}
