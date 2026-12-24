import AppKit
import NenpiCore
import SwiftUI

@MainActor
struct PopoverView: View {
  let model: AppModel
  let onOpenSettings: () -> Void
  var onHeightChange: ((CGFloat) -> Void)? = nil

  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

  var body: some View {
    let localization = model.localization
    let formatters = Formatters(timeZone: .current)
    let moneyFormatter = MoneyFormatter()
    let now = Date()

    VStack(spacing: 0) {
      header(localization: localization, formatters: formatters)
      Divider()
      cards(
        localization: localization,
        formatters: formatters,
        moneyFormatter: moneyFormatter,
        now: now
      )
      Divider()
      footer(localization: localization)
    }
    .frame(width: 352)
    .fixedSize(horizontal: false, vertical: true)
    .background(
      reduceTransparency
        ? Color(nsColor: .windowBackgroundColor)
        : Color.clear
    )
    .background(heightReader)
  }

  private func header(localization: Localization, formatters: Formatters) -> some View {
    HStack(spacing: 8) {
      glyph
      Text("Nenpi")
        .font(.headline)
      Spacer(minLength: 8)
      Group {
        if let lastUpdated = model.store.lastUpdated {
          Text(localization.t("header.updated", [formatters.time(lastUpdated)]))
        } else {
          Text(localization.t("header.notUpdated"))
        }
      }
      .font(.caption)
      .foregroundStyle(.secondary)
      .monospacedDigit()
      .lineLimit(1)
      Button {
        Task { await model.store.refreshAll() }
      } label: {
        Group {
          if model.store.isRefreshing {
            ProgressView()
              .controlSize(.small)
          } else {
            Image(systemName: "arrow.clockwise")
              .font(.system(size: 12, weight: .medium))
          }
        }
        .frame(width: 22, height: 22)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .disabled(model.store.isRefreshing)
      .foregroundStyle(.secondary)
      .accessibilityLabel(localization.t("accessibility.refresh"))
      .help(localization.t("action.refresh"))
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
  }

  private var glyph: some View {
    Group {
      if let image = Self.menuBarGlyph() {
        Image(nsImage: image)
          .renderingMode(.template)
          .resizable()
          .interpolation(.high)
          .foregroundStyle(Color.primary)
          .frame(width: 16, height: 16)
      } else {
        Image(systemName: "flame.fill")
          .font(.system(size: 14))
          .foregroundStyle(Color.primary)
          .frame(width: 16, height: 16)
      }
    }
    .accessibilityHidden(true)
  }

  @ViewBuilder
  private func cards(
    localization: Localization,
    formatters: Formatters,
    moneyFormatter: MoneyFormatter,
    now: Date
  ) -> some View {
    let style = model.displayStyle
    if style == .dense {
      VStack(spacing: 0) {
        ForEach(Array(model.store.cards.indices), id: \.self) { index in
          if index > 0 {
            Divider().padding(.vertical, 9)
          }
          ProviderCardView(
            card: model.store.cards[index],
            style: style,
            localization: localization,
            formatters: formatters,
            moneyFormatter: moneyFormatter,
            now: now,
            onOpenSettings: onOpenSettings,
            showExtraCredits: model.showExtraCredits,
            showCountdownForecast: model.showCountdownForecast,
            showDollarAmounts: model.store.cards[index].provider == .commandCode ? model.showCommandCodeDollars : true,
            forecasts: model.store.forecast(for: model.store.cards[index].provider),
            planNameOverride: model.store.cards[index].provider == .openCodeGo ? model.openCodePlan.badgeText : nil
          )
        }
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 10)
    } else {
      VStack(spacing: 8) {
        ForEach(model.store.cards, id: \.provider) { card in
          ProviderCardView(
            card: card,
            style: style,
            localization: localization,
            formatters: formatters,
            moneyFormatter: moneyFormatter,
            now: now,
            onOpenSettings: onOpenSettings,
            showExtraCredits: model.showExtraCredits,
            showCountdownForecast: model.showCountdownForecast,
            showDollarAmounts: card.provider == .commandCode ? model.showCommandCodeDollars : true,
            forecasts: model.store.forecast(for: card.provider),
            planNameOverride: card.provider == .openCodeGo ? model.openCodePlan.badgeText : nil
          )
        }
      }
      .padding(12)
    }
  }

  private func footer(localization: Localization) -> some View {
    let summary = model.store.summary
    return HStack(spacing: 8) {
      Circle()
        .fill(statusColor(for: summary))
        .frame(width: 6, height: 6)
        .accessibilityHidden(true)
      Text(localization.t(summary.statusKey, summary.statusArguments))
        .font(.caption)
        .foregroundStyle(.secondary)
        .monospacedDigit()
        .lineLimit(2)
        .fixedSize(horizontal: false, vertical: true)
        .layoutPriority(1)
      Spacer(minLength: 8)
      Button(localization.t("action.settings")) {
        onOpenSettings()
      }
      .buttonStyle(.plain)
      .font(.caption)
      .foregroundStyle(.secondary)
      .accessibilityLabel(localization.t("accessibility.settings"))
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
  }

  private func statusColor(for summary: UsageSummary) -> Color {
    if summary.limitsReached > 0 {
      return Color(nsColor: .systemRed)
    }
    if summary.providersNotRefreshing > 0 {
      return Color(nsColor: .systemOrange)
    }
    return Color(nsColor: .systemGreen)
  }

  private var heightReader: some View {
    GeometryReader { proxy in
      Color.clear
        .onChange(of: proxy.size.height, initial: true) { _, height in
          onHeightChange?(height)
        }
    }
  }

  private static func menuBarGlyph() -> NSImage? {
    guard let url = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "pdf"),
      let image = NSImage(contentsOf: url)
    else {
      return nil
    }
    image.isTemplate = true
    image.size = NSSize(width: 16, height: 16)
    return image
  }
}
