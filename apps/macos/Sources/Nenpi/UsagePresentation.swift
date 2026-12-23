import NenpiCore
import SwiftUI

@MainActor
struct UsagePresentation {
  let localization: Localization
  let formatters: Formatters
  let moneyFormatter: MoneyFormatter
  let now: Date

  func label(_ window: UsageWindow) -> String {
    localization.t(window.id.labelKey)
  }

  func plainValue(_ window: UsageWindow) -> String {
    switch window.value {
    case .money(let used, let cap, _):
      let usedText = moneyFormatter.string(from: used)
      if let cap {
        return localization.t("window.of", [usedText, moneyFormatter.string(from: cap)])
      }
      return usedText
    case .percent(let points):
      return formatters.percent(points)
    case .remainingCredits(let remaining):
      return localization.t("window.left", [moneyFormatter.string(from: remaining)])
    }
  }

  func styledValue(_ window: UsageWindow) -> Text {
    switch window.value {
    case .money(let used, let cap, _):
      let usedText = Text(moneyFormatter.string(from: used)).fontWeight(.semibold)
      if let cap {
        let suffix = localization.t("window.of", ["", moneyFormatter.string(from: cap)])
        return usedText + Text(suffix)
      }
      return usedText
    case .percent(let points):
      return Text(formatters.percent(points)).fontWeight(.semibold)
    case .remainingCredits(let remaining):
      return Text(localization.t("window.left", [moneyFormatter.string(from: remaining)]))
        .fontWeight(.semibold)
    }
  }

  func footerPieces(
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
    if case .money(_, let cap, let remaining) = window.value {
      if includePercent, cap != nil, let fraction = window.fraction, fraction.isFinite {
        pieces.append(formatters.percent(fraction * 100))
      }
      if let remaining {
        pieces.append(localization.t("window.left", [moneyFormatter.string(from: remaining)]))
      }
    }
    if let resetAt = window.resetAt {
      pieces.append(localization.t("window.reset", [
        formatters.resetDate(resetAt, now: now)
      ]))
    }
    return pieces
  }

  func footerText(
    _ window: UsageWindow,
    includeStatus: Bool = true,
    includePercent: Bool = true
  ) -> String {
    footerPieces(window, includeStatus: includeStatus, includePercent: includePercent)
      .joined(separator: " · ")
  }

  func resetText(_ window: UsageWindow) -> String? {
    guard let resetAt = window.resetAt else { return nil }
    return localization.t("window.reset", [
      formatters.resetDate(resetAt, now: now)
    ])
  }

  func ringUnit(_ window: UsageWindow) -> String? {
    guard window.barFraction != nil else { return nil }
    switch window.value {
    case .money:
      return localization.t("ring.ofCap")
    case .percent, .remainingCredits:
      return localization.t("ring.used")
    }
  }

  func footerColor(_ window: UsageWindow) -> Color {
    switch window.level {
    case .reached: return Color(nsColor: .systemRed)
    case .warning: return Color(nsColor: .systemOrange)
    case .normal: return Color(nsColor: .secondaryLabelColor)
    }
  }

  func color(for level: UsageLevel) -> Color {
    switch level {
    case .reached: return Color(nsColor: .systemRed)
    case .warning: return Color(nsColor: .systemOrange)
    case .normal: return Color(nsColor: .systemGreen)
    }
  }

  func percentText(_ window: UsageWindow) -> String? {
    guard case .money(_, let cap, _) = window.value, cap != nil,
      let fraction = window.fraction, fraction.isFinite
    else { return nil }
    return formatters.percent(fraction * 100)
  }

  func ringValue(_ window: UsageWindow) -> String {
    if let fraction = window.fraction, fraction.isFinite {
      return formatters.percent(fraction * 100)
    }
    switch window.value {
    case .money(let used, _, _):
      return moneyFormatter.string(from: used)
    case .remainingCredits(let remaining):
      return moneyFormatter.string(from: remaining)
    case .percent(let points):
      return formatters.percent(points)
    }
  }

  func ringDetail(_ window: UsageWindow) -> String? {
    switch window.value {
    case .money(let used, let cap, _):
      guard let cap else { return nil }
      return "\(moneyFormatter.string(from: used)) / \(moneyFormatter.string(from: cap))"
    case .remainingCredits(let remaining):
      return localization.t("window.left", [moneyFormatter.string(from: remaining)])
    case .percent:
      return nil
    }
  }

  func accessibilityLabel(_ window: UsageWindow) -> String {
    [label(window), plainValue(window), footerPieces(window).joined(separator: ", ")]
      .filter { !$0.isEmpty }
      .joined(separator: ", ")
  }

  func accessibilityValue(_ window: UsageWindow) -> String? {
    guard let fraction = window.barFraction else { return nil }
    return localization.t("accessibility.usageBar", [
      label(window),
      formatters.percent(fraction * 100)
    ])
  }
}
