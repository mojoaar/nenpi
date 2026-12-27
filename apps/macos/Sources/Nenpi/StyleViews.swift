import NenpiCore
import SwiftUI

@MainActor
private struct StyleBar: View {
  let fraction: Double?
  let color: Color
  let height: CGFloat

  @Environment(\.colorSchemeContrast) private var colorSchemeContrast

  var body: some View {
    GeometryReader { geometry in
      let clamped = max(0, min(fraction ?? 0, 1))
      let fillWidth = clamped * geometry.size.width
      ZStack(alignment: .leading) {
        Capsule()
          .fill(Color.primary.opacity(colorSchemeContrast == .increased ? 0.20 : 0.08))
        if fillWidth > 0 {
          Capsule()
            .fill(color)
            .frame(width: fillWidth)
        }
      }
    }
    .frame(height: height)
    .animation(.easeInOut(duration: 0.25), value: fraction)
  }
}

@MainActor
private struct UsageRingView: View {
  let fraction: Double?
  let isBalance: Bool
  let color: Color
  let valueColor: Color
  let value: String
  let unit: String?
  let diameter: CGFloat
  let lineWidth: CGFloat
  let valueSize: CGFloat

  @Environment(\.colorSchemeContrast) private var colorSchemeContrast

  var body: some View {
    ZStack {
      if isBalance {
        Circle()
          .fill(Color(nsColor: .systemBlue))
      } else {
        Circle()
          .stroke(
            Color.primary.opacity(colorSchemeContrast == .increased ? 0.20 : 0.10),
            lineWidth: lineWidth
          )
          .padding(lineWidth / 2)
        if let fraction {
          let clamped = max(0, min(fraction, 1))
          if clamped > 0 {
            Circle()
              .trim(from: 0, to: clamped)
              .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
              .rotationEffect(.degrees(-90))
              .padding(lineWidth / 2)
              .animation(.easeInOut(duration: 0.25), value: clamped)
          }
        }
      }
      VStack(spacing: 0) {
        Text(value)
          .font(.system(size: valueSize, weight: .semibold))
          .monospacedDigit()
          .foregroundStyle(isBalance ? Color.white : valueColor)
          .lineLimit(1)
          .minimumScaleFactor(0.6)
        if let unit {
          Text(unit)
            .font(.system(size: 7.5))
            .foregroundStyle(isBalance ? Color.white.opacity(0.85) : Color.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
      }
      .padding(lineWidth + 2)
    }
    .frame(width: diameter, height: diameter)
    .accessibilityHidden(true)
  }
}

@MainActor
struct FocusWindowsView: View {
  let snapshot: ProviderSnapshot
  let localization: Localization
  let formatters: Formatters
  let moneyFormatter: MoneyFormatter
  let now: Date
  let showCountdownForecast: Bool
  let showDollarAmounts: Bool
  let forecasts: [WindowID: UsageForecast]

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
    if let focus = snapshot.focusWindow {
      VStack(alignment: .leading, spacing: 9) {
        Text(localization.t(focus.id.labelKey).uppercased())
          .font(.caption2.weight(.semibold))
          .foregroundStyle(.secondary)
          .lineLimit(1)
          .accessibilityHidden(true)
        hero(focus)
        let extras = snapshot.windows.filter { $0.id != focus.id }
        if !extras.isEmpty {
          VStack(spacing: 6) {
            ForEach(extras) { miniRow($0) }
          }
          .padding(.top, 8)
          .overlay(alignment: .top) {
            Divider().opacity(0.6)
          }
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func hero(_ window: UsageWindow) -> some View {
    HStack(alignment: .center, spacing: 12) {
      UsageRingView(
        fraction: window.barFraction,
        isBalance: window.isBalanceOnly,
        color: presentation.color(for: window.level),
        valueColor: window.level == .normal
          ? Color.primary
          : presentation.color(for: window.level),
        value: presentation.ringValue(window),
        unit: presentation.ringUnit(window),
        diameter: 60,
        lineWidth: 5,
        valueSize: 12.5
      )
      VStack(alignment: .leading, spacing: 4) {
        heroTitle(window)
        let showsStatus = showsBigStatus(window)
        let subline = presentation.footerText(
          window,
          includeStatus: !showsStatus,
          includePercent: false
        )
        if !subline.isEmpty {
          Text(subline)
            .font(.caption2)
            .foregroundStyle(presentation.footerColor(window))
            .monospacedDigit()
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      Spacer(minLength: 0)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(presentation.accessibilityLabel(window))
    .accessibilityValue(presentation.accessibilityValue(window) ?? "")
  }

  @ViewBuilder
  private func heroTitle(_ window: UsageWindow) -> some View {
    if case .money = window.value {
      presentation.styledValue(window)
        .font(.system(size: 19))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    } else if let status = statusText(window.level) {
      Text(status)
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(presentation.color(for: window.level))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    } else {
      Text(presentation.plainValue(window))
        .font(.system(size: 18, weight: .semibold))
        .monospacedDigit()
        .lineLimit(1)
    }
  }

  private func showsBigStatus(_ window: UsageWindow) -> Bool {
    if case .money = window.value { return false }
    return window.level != .normal
  }

  private func statusText(_ level: UsageLevel) -> String? {
    switch level {
    case .reached: return localization.t("window.limitReached")
    case .warning: return localization.t("window.almostAtLimit")
    case .normal: return nil
    }
  }

  private func miniRow(_ window: UsageWindow) -> some View {
    let footer = presentation.footerText(window, includePercent: false)
    return VStack(alignment: .leading, spacing: 2) {
      HStack(spacing: 8) {
        Text(presentation.label(window))
          .font(.caption2)
          .foregroundStyle(.secondary)
          .lineLimit(1)
          .minimumScaleFactor(0.75)
          .frame(width: 48, alignment: .leading)
        if window.isBalanceOnly {
          Spacer(minLength: 0)
        } else {
          StyleBar(
            fraction: window.barFraction,
            color: presentation.color(for: window.level),
            height: 4
          )
        }
        HStack(spacing: 4) {
          presentation.styledValue(window)
            .font(.system(size: 10))
            .monospacedDigit()
          if let percent = presentation.percentText(window) {
            Text(percent)
              .font(.system(size: 10))
              .foregroundStyle(.secondary)
              .monospacedDigit()
          }
        }
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .layoutPriority(1)
      }
      if !footer.isEmpty {
        Text(footer)
          .font(.caption2)
          .foregroundStyle(presentation.footerColor(window))
          .monospacedDigit()
          .fixedSize(horizontal: false, vertical: true)
          .padding(.leading, 56)
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(presentation.accessibilityLabel(window))
  }
}

@MainActor
struct RingsWindowsView: View {
  let snapshot: ProviderSnapshot
  let localization: Localization
  let formatters: Formatters
  let moneyFormatter: MoneyFormatter
  let now: Date
  let showCountdownForecast: Bool
  let showDollarAmounts: Bool
  let forecasts: [WindowID: UsageForecast]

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
    HStack(alignment: .top, spacing: 4) {
      ForEach(snapshot.windows) { window in
        ringItem(window)
      }
    }
  }

  @ViewBuilder
  private func ringItem(_ window: UsageWindow) -> some View {
    let content = VStack(spacing: 0) {
      UsageRingView(
        fraction: window.barFraction,
        isBalance: window.isBalanceOnly,
        color: presentation.color(for: window.level),
        valueColor: window.level == .normal
          ? Color.primary
          : presentation.color(for: window.level),
        value: presentation.ringValue(window),
        unit: presentation.ringUnit(window),
        diameter: 58,
        lineWidth: 5,
        valueSize: 12.5
      )
      Text(presentation.label(window))
        .font(.system(size: 10, weight: .medium))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .padding(.top, 5)
      if let detail = presentation.ringDetail(window) {
        Text(detail)
          .font(.system(size: 8.5))
          .foregroundStyle(.secondary)
          .monospacedDigit()
          .lineLimit(1)
          .minimumScaleFactor(0.65)
          .padding(.top, 1)
      }
      if let reset = presentation.resetText(window) {
        Text(reset)
          .font(.system(size: 8))
          .foregroundStyle(.secondary)
          .monospacedDigit()
          .multilineTextAlignment(.center)
          .lineLimit(2)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 2)
      }
      if let forecast = presentation.forecastText(window) {
        Text(forecast)
          .font(.system(size: 8))
          .foregroundStyle(.secondary)
          .monospacedDigit()
          .multilineTextAlignment(.center)
          .lineLimit(2)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 1)
      }
    }
    .frame(maxWidth: .infinity, alignment: .top)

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
}

@MainActor
struct DenseWindowsView: View {
  let snapshot: ProviderSnapshot
  let localization: Localization
  let formatters: Formatters
  let moneyFormatter: MoneyFormatter
  let now: Date
  let showCountdownForecast: Bool
  let showDollarAmounts: Bool
  let forecasts: [WindowID: UsageForecast]

  private static let labelWidth: CGFloat = 52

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
    VStack(alignment: .leading, spacing: 0) {
      ForEach(snapshot.windows) { window in
        denseRow(window)
      }
    }
  }

  @ViewBuilder
  private func denseRow(_ window: UsageWindow) -> some View {
    let footer = presentation.footerText(window, includePercent: false)
    let content = VStack(alignment: .leading, spacing: 3) {
      HStack(spacing: 6) {
        Text(presentation.label(window))
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(1)
          .minimumScaleFactor(0.75)
          .frame(width: Self.labelWidth, alignment: .leading)
        if window.isBalanceOnly {
          Spacer(minLength: 8)
        } else {
          StyleBar(
            fraction: window.barFraction,
            color: presentation.color(for: window.level),
            height: 4
          )
        }
        HStack(spacing: 4) {
          presentation.styledValue(window)
            .font(.system(size: 11))
            .monospacedDigit()
          if let percent = presentation.percentText(window) {
            Text(percent)
              .font(.system(size: 10))
              .foregroundStyle(.secondary)
              .monospacedDigit()
          }
        }
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .layoutPriority(1)
      }
      if !footer.isEmpty {
        Text(footer)
          .font(.caption2)
          .foregroundStyle(presentation.footerColor(window))
          .monospacedDigit()
          .fixedSize(horizontal: false, vertical: true)
          .padding(.leading, Self.labelWidth + 6)
      }
    }
    .padding(.vertical, 4)
    .frame(maxWidth: .infinity, alignment: .leading)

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
}
