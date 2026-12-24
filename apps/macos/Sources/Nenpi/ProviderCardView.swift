import NenpiCore
import SwiftUI

@MainActor
struct ProviderCardView: View {
  private static let unauthorizedKey = "error.unauthorized"
  private static let forbiddenKey = "error.forbidden"

  let card: ProviderCardState
  let style: DisplayStyle
  let localization: Localization
  let formatters: Formatters
  let moneyFormatter: MoneyFormatter
  let now: Date
  let onOpenSettings: () -> Void
  let showExtraCredits: Bool
  let showCountdownForecast: Bool
  let showDollarAmounts: Bool
  let forecasts: [WindowID: UsageForecast]
  let planNameOverride: String?

  @Environment(\.colorSchemeContrast) private var colorSchemeContrast

  private var bodyMinHeight: CGFloat {
    switch style {
    case .cards, .focus: return 152
    case .rings: return 118
    case .dense: return 72
    }
  }

  private var loadedMinHeight: CGFloat? {
    style == .dense ? nil : bodyMinHeight
  }

  var body: some View {
    VStack(alignment: .leading, spacing: style == .dense ? 6 : 9) {
      topLine
      bodyContent
    }
    .padding(style == .dense ? 0 : 10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
      RoundedRectangle(cornerRadius: 11, style: .continuous)
        .fill(style == .dense
          ? Color.clear
          : Color.primary.opacity(colorSchemeContrast == .increased ? 0.07 : 0.05))
    )
    .overlay(
      RoundedRectangle(cornerRadius: 11, style: .continuous)
        .strokeBorder(
          style == .dense
            ? Color.clear
            : Color.primary.opacity(colorSchemeContrast == .increased ? 0.26 : 0.08),
          lineWidth: 1
        )
    )
  }

  private var topLine: some View {
    HStack(alignment: .center, spacing: 6) {
      Text(localization.t(card.provider.nameKey))
        .font(.system(size: 13, weight: .semibold))
        .lineLimit(1)
        .layoutPriority(1)
      if let plan = planNameOverride ?? card.snapshot?.planName, !plan.isEmpty {
        Text(plan.uppercased())
          .font(.caption2.weight(.semibold))
          .foregroundStyle(Color.primary.opacity(0.75))
          .lineLimit(1)
          .padding(.horizontal, 6)
          .padding(.vertical, 2)
          .background(Capsule().fill(Color.primary.opacity(0.08)))
      }
      if card.snapshot?.details?.moat != nil {
        Text("MOAT")
          .font(.caption2.weight(.semibold))
          .foregroundStyle(Color(nsColor: .systemOrange))
          .lineLimit(1)
          .padding(.horizontal, 6)
          .padding(.vertical, 2)
          .background(Capsule().fill(Color(nsColor: .systemOrange).opacity(0.14)))
      }
      Spacer(minLength: 6)
      if let account = card.snapshot?.accountName, !account.isEmpty {
        Text(account)
          .font(.caption2)
          .foregroundStyle(.secondary)
          .lineLimit(1)
          .truncationMode(.middle)
      }
    }
    .frame(minHeight: 20)
  }

  @ViewBuilder
  private var bodyContent: some View {
    switch card.state {
    case .loading:
      if let snapshot = card.snapshot {
        windows(snapshot)
      } else {
        placeholders
      }
    case .ok:
      if let snapshot = card.snapshot {
        windows(snapshot)
      } else {
        placeholders
      }
    case .stale(let errorKey, let lastSuccess):
      if let snapshot = card.snapshot {
        VStack(alignment: .leading, spacing: 8) {
          windows(snapshot)
          Text(localization.t("state.stale", [formatters.time(lastSuccess)]))
            .font(.caption2)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .fixedSize(horizontal: false, vertical: true)
        }
      } else {
        message(
          localization.t(errorKey),
          showSettings: errorKey == Self.unauthorizedKey || errorKey == Self.forbiddenKey
        )
      }
    case .missingCredentials:
      message(localization.t("state.missingKey"), showSettings: true)
    case .failed(let errorKey):
      message(
        localization.t(errorKey),
        showSettings: errorKey == Self.unauthorizedKey || errorKey == Self.forbiddenKey || errorKey == "error.keychainDenied"
      )
    }
  }

  private func windows(_ snapshot: ProviderSnapshot) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      windowsContent(snapshot)
        .frame(maxWidth: .infinity, minHeight: loadedMinHeight, alignment: .topLeading)
      if let details = snapshot.details {
        ProviderDetailsView(
          provider: card.provider,
          details: details,
          localization: localization,
          formatters: formatters,
          moneyFormatter: moneyFormatter,
          now: now,
          showExtraCredits: showExtraCredits,
          showDollarAmounts: showDollarAmounts
        )
      }
    }
  }

  @ViewBuilder
  private func windowsContent(_ snapshot: ProviderSnapshot) -> some View {
    switch style {
    case .cards:
      VStack(alignment: .leading, spacing: 8) {
        ForEach(snapshot.windows) { window in
          UsageRowView(
            window: window,
            localization: localization,
            formatters: formatters,
            moneyFormatter: moneyFormatter,
            now: now,
            showCountdownForecast: showCountdownForecast,
            showDollarAmounts: showDollarAmounts,
            forecasts: forecasts
          )
        }
      }
    case .focus:
      FocusWindowsView(
        snapshot: snapshot,
        localization: localization,
        formatters: formatters,
        moneyFormatter: moneyFormatter,
        now: now,
        showCountdownForecast: showCountdownForecast,
        showDollarAmounts: showDollarAmounts,
        forecasts: forecasts
      )
    case .rings:
      RingsWindowsView(
        snapshot: snapshot,
        localization: localization,
        formatters: formatters,
        moneyFormatter: moneyFormatter,
        now: now,
        showCountdownForecast: showCountdownForecast,
        showDollarAmounts: showDollarAmounts,
        forecasts: forecasts
      )
    case .dense:
      DenseWindowsView(
        snapshot: snapshot,
        localization: localization,
        formatters: formatters,
        moneyFormatter: moneyFormatter,
        now: now,
        showCountdownForecast: showCountdownForecast,
        showDollarAmounts: showDollarAmounts,
        forecasts: forecasts
      )
    }
  }

  private var placeholders: some View {
    VStack(spacing: 14) {
      ForEach(0..<3, id: \.self) { _ in
        Capsule()
          .fill(Color.primary.opacity(0.06))
          .frame(maxWidth: .infinity)
          .frame(height: 22)
      }
    }
    .frame(maxWidth: .infinity, minHeight: bodyMinHeight, alignment: .center)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(localization.t("header.notUpdated"))
  }

  private func message(_ text: String, showSettings: Bool) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(text)
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .multilineTextAlignment(.leading)
      if showSettings {
        Button(localization.t("action.openSettings")) {
          onOpenSettings()
        }
        .buttonStyle(.plain)
        .font(.caption.weight(.medium))
        .foregroundStyle(Color.accentColor)
      }
    }
    .frame(maxWidth: .infinity, minHeight: bodyMinHeight, alignment: .leading)
  }
}
