import NenpiCore
import SwiftUI

@MainActor
struct UsageRowView: View {
  let window: UsageWindow
  let localization: Localization
  let formatters: Formatters
  let moneyFormatter: MoneyFormatter
  let now: Date
  let showCountdownForecast: Bool
  let showDollarAmounts: Bool
  let forecasts: [WindowID: UsageForecast]

  @Environment(\.colorSchemeContrast) private var colorSchemeContrast

  private var presentation: UsagePresentation {
    UsagePresentation(
      localization: localization,
      formatters: formatters,
      moneyFormatter: moneyFormatter,
      now: now,
      showCountdownForecast: showCountdownForecast,
      showDollarAmounts: showDollarAmounts,
      forecasts: forecasts
    )
  }

  var body: some View {
    if let fraction = window.barFraction {
      content
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(presentation.accessibilityLabel(window))
        .accessibilityValue(localization.t("accessibility.usageBar", [
          presentation.label(window),
          formatters.usagePercent(fraction * 100)
        ]))
    } else {
      content
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(presentation.accessibilityLabel(window))
    }
  }

  private var content: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text(presentation.label(window))
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(1)
        Spacer(minLength: 8)
        presentation.styledValue(window)
          .font(.system(size: 12))
          .monospacedDigit()
          .lineLimit(1)
          .fixedSize(horizontal: true, vertical: false)
          .layoutPriority(1)
      }
      if let fraction = window.barFraction {
        bar(fraction: fraction)
      }
      if !presentation.footerText(window).isEmpty {
        Text(presentation.footerText(window))
          .font(.caption2)
          .foregroundStyle(presentation.footerColor(window))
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

  private var barColor: Color {
    presentation.color(for: window.level)
  }
}
