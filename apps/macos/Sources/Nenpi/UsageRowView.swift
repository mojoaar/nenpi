import NenpiCore
import SwiftUI

@MainActor
struct UsageRowView: View {
  let window: UsageWindow
  let localization: Localization
  let formatters: Formatters
  let moneyFormatter: MoneyFormatter
  let now: Date

  @Environment(\.colorSchemeContrast) private var colorSchemeContrast

  var body: some View {
    if let fraction = window.barFraction {
      content
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rowAccessibilityLabel)
        .accessibilityValue(localization.t("accessibility.usageBar", [
          labelText,
          formatters.percent(fraction * 100)
        ]))
    } else {
      content
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rowAccessibilityLabel)
    }
  }

  private var content: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text(labelText)
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(1)
        Spacer(minLength: 8)
        styledValue
          .font(.system(size: 12))
          .monospacedDigit()
          .lineLimit(1)
          .fixedSize(horizontal: true, vertical: false)
          .layoutPriority(1)
      }
      if let fraction = window.barFraction {
        bar(fraction: fraction)
      }
      if !footerText.isEmpty {
        Text(footerText)
          .font(.caption2)
          .foregroundStyle(footerColor)
          .monospacedDigit()
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  private func bar(fraction: Double) -> some View {
    GeometryReader { geometry in
      let fillWidth = max(0, min(fraction, 1)) * geometry.size.width
      ZStack(alignment: .leading) {
        Capsule()
          .fill(Color.primary.opacity(colorSchemeContrast == .increased ? 0.20 : 0.08))
        if fillWidth > 0 {
          Capsule()
            .fill(barColor)
            .frame(width: fillWidth)
        }
      }
    }
    .frame(height: 5)
    .animation(.easeInOut(duration: 0.25), value: fraction)
  }

  private var labelText: String {
    localization.t(window.id.labelKey)
  }

  private var plainValue: String {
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

  private var styledValue: Text {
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

  private var footerPieces: [String] {
    var pieces: [String] = []
    switch window.level {
    case .reached:
      pieces.append(localization.t("window.limitReached"))
    case .warning:
      pieces.append(localization.t("window.almostAtLimit"))
    case .normal:
      break
    }
    if case .money(_, let cap, let remaining) = window.value {
      if cap != nil, let fraction = window.fraction, fraction.isFinite {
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

  private var footerText: String {
    footerPieces.joined(separator: " · ")
  }

  private var footerColor: Color {
    switch window.level {
    case .reached: return Color(nsColor: .systemRed)
    case .warning: return Color(nsColor: .systemOrange)
    case .normal: return Color(nsColor: .secondaryLabelColor)
    }
  }

  private var barColor: Color {
    switch window.level {
    case .reached: return Color(nsColor: .systemRed)
    case .warning: return Color(nsColor: .systemOrange)
    case .normal: return Color(nsColor: .systemGreen)
    }
  }

  private var rowAccessibilityLabel: String {
    [labelText, plainValue, footerPieces.joined(separator: ", ")]
      .filter { !$0.isEmpty }
      .joined(separator: ", ")
  }
}
