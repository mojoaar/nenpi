import AppKit
import Foundation
import NenpiCore
import SwiftUI
import WidgetKit

@MainActor
private func widgetPresentation(for card: ProviderCardState, entry: WidgetEntry) -> UsagePresentation {
  UsagePresentation(
    localization: entry.localization,
    formatters: Formatters(),
    moneyFormatter: MoneyFormatter(),
    now: entry.date,
    showCountdownForecast: entry.settings.showCountdownForecast,
    showDollarAmounts: card.provider == .commandCode ? entry.settings.showCommandCodeDollars : true,
    forecasts: entry.forecasts[card.provider] ?? [:]
  )
}

private func widgetDeepSeekRateText(now: Date, localization: Localization) -> String {
  let tier = DeepSeekRateSchedule.tier(at: now)
  if let next = DeepSeekRateSchedule.nextTransition(after: now), next > now {
    let countdown = UsagePresentation.durationText(next.timeIntervalSince(now), localization: localization)
    return localization.t(tier == .peak ? "deepSeek.peakCountdown" : "deepSeek.offPeakCountdown", [countdown])
  }
  return localization.t(tier == .peak ? "deepSeek.peak" : "deepSeek.offPeak")
}

private func widgetStateText(for card: ProviderCardState, entry: WidgetEntry) -> String? {
  let formatters = Formatters()
  switch card.state {
  case .ok, .loading:
    return nil
  case .missingCredentials:
    return entry.localization.t("state.missingKey")
  case .failed(let errorKey):
    return entry.localization.t(errorKey)
  case .stale(let errorKey, let lastSuccess):
    if errorKey == "state.missingKey" {
      return "\(entry.localization.t("state.missingKey")) · \(entry.localization.t("header.updated", [formatters.time(lastSuccess)]))"
    }
    return entry.localization.t("state.stale", [formatters.time(lastSuccess)])
  }
}

@MainActor
struct WidgetStyleEntryView: View {
  @Environment(\.widgetFamily) private var family
  let entry: WidgetEntry
  let style: DisplayStyle
  let selection: ProviderID?

  private var displayedCards: [ProviderCardState] {
    guard style == .focus || style == .rings, family == .systemSmall else {
      return entry.cards
    }
    let chosen = WidgetProviderChooser.selectedCard(from: entry.cards, selection: selection)
      ?? WidgetProviderChooser.selectedCard(from: entry.cards, selection: nil)
    return chosen.map { [$0] } ?? []
  }

  var body: some View {
    Group {
      if displayedCards.isEmpty {
        Text(entry.localization.t("widget.noProviders"))
          .font(.system(size: 10, weight: .medium))
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        content(cards: displayedCards)
      }
    }
    .widgetURL(URL(string: "nenpi://show"))
    .environment(\.colorScheme, .dark)
  }

  @ViewBuilder
  private func content(cards: [ProviderCardState]) -> some View {
    switch style {
    case .cards:
      WidgetCardsView(entry: entry, cards: cards, family: family)
    case .focus:
      WidgetFocusView(entry: entry, cards: cards, family: family)
    case .rings:
      WidgetRingsView(entry: entry, cards: cards, family: family)
    case .dense:
      WidgetDenseView(entry: entry, cards: cards, family: family)
    }
  }
}

private func providerPlanName(for card: ProviderCardState, settings: WidgetSharedSettings) -> String? {
  if card.provider == .openCodeGo, let override = settings.openCodePlan.badgeText {
    return override
  }
  return card.snapshot?.planName
}

struct WidgetProviderHeader: View {
  let card: ProviderCardState
  let entry: WidgetEntry
  var fontSize: CGFloat = 11
  var showStatusDot = true

  private var planName: String? {
    providerPlanName(for: card, settings: entry.settings)
  }

  private var focusColor: Color {
    guard let snapshot = card.snapshot, let focus = snapshot.focusWindow else {
      return Color(nsColor: .secondaryLabelColor)
    }
    return widgetPresentation(for: card, entry: entry).color(for: focus.level)
  }

  var body: some View {
    HStack(spacing: 4) {
      if showStatusDot {
        Circle()
          .fill(focusColor)
          .frame(width: 5, height: 5)
      }
      Text(entry.localization.t(card.provider.nameKey))
        .font(.system(size: fontSize, weight: .semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
      if let planName, !planName.isEmpty {
        Text(planName.uppercased())
          .font(.system(size: max(6, fontSize * 0.58), weight: .semibold))
          .foregroundStyle(.secondary)
          .padding(.horizontal, 3)
          .padding(.vertical, 1)
          .background(Capsule().fill(Color.primary.opacity(0.08)))
          .lineLimit(1)
      }
      if card.snapshot?.details?.moat != nil {
        Text("MOAT")
          .font(.system(size: max(6, fontSize * 0.58), weight: .semibold))
          .foregroundStyle(Color(nsColor: .systemOrange))
          .lineLimit(1)
      }
      Spacer(minLength: 2)
    }
  }
}

struct WidgetStateLineView: View {
  let card: ProviderCardState
  let entry: WidgetEntry

  var body: some View {
    if let message = widgetStateText(for: card, entry: entry) {
      Text(message)
        .font(.system(size: 7.5, weight: .medium))
        .foregroundStyle(.secondary)
        .lineLimit(2)
        .minimumScaleFactor(0.7)
    }
  }
}

struct WidgetBalanceCoin: View {
  let text: String
  let diameter: CGFloat
  let valueSize: CGFloat

  var body: some View {
    ZStack {
      Circle()
        .fill(Color(nsColor: .systemBlue))
      Text(text)
        .font(.system(size: valueSize, weight: .semibold))
        .monospacedDigit()
        .foregroundStyle(.white)
        .lineLimit(1)
        .minimumScaleFactor(0.45)
        .frame(maxWidth: diameter * 0.76)
    }
    .frame(width: diameter, height: diameter)
  }
}

struct WidgetUsageRing: View {
  let window: UsageWindow
  let presentation: UsagePresentation
  let diameter: CGFloat
  let lineWidth: CGFloat
  let valueSize: CGFloat

  var body: some View {
    if window.isBalanceOnly {
      WidgetBalanceCoin(
        text: presentation.ringValue(window),
        diameter: diameter,
        valueSize: valueSize
      )
    } else {
      ZStack {
        Circle()
          .stroke(Color.primary.opacity(0.12), lineWidth: lineWidth)
        if let fraction = window.barFraction, fraction.isFinite {
          Circle()
            .trim(from: 0, to: min(max(fraction, 0), 1))
            .stroke(
              presentation.color(for: window.level),
              style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
            )
            .rotationEffect(.degrees(-90))
        }
        VStack(spacing: 0) {
          Text(presentation.ringValue(window))
            .font(.system(size: valueSize, weight: .semibold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.55)
          if let unit = presentation.ringUnit(window), !unit.isEmpty {
            Text(unit)
              .font(.system(size: max(5, valueSize * 0.52)))
              .foregroundStyle(.secondary)
              .lineLimit(1)
          }
        }
        .frame(width: diameter * 0.72)
      }
      .frame(width: diameter, height: diameter)
    }
  }
}

struct WidgetBar: View {
  let fraction: Double
  let color: Color
  var height: CGFloat = 3

  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: .leading) {
        Capsule()
          .fill(Color.primary.opacity(0.10))
        Capsule()
          .fill(color)
          .frame(width: max(height, geometry.size.width * min(max(fraction, 0), 1)))
      }
    }
    .frame(height: height)
  }
}

struct WidgetCardSurface<Content: View>: View {
  @ViewBuilder let content: Content

  var body: some View {
    content
  }
}

struct WidgetProviderDetailsView: View {
  let card: ProviderCardState
  let entry: WidgetEntry
  var maxLines = 4

  private var lines: [WidgetDetailLine] {
    guard let details = card.snapshot?.details else { return [] }
    let localization = entry.localization
    let money = MoneyFormatter()
    let formatters = Formatters()
    let showDollars = card.provider == .commandCode ? entry.settings.showCommandCodeDollars : true
    var result: [WidgetDetailLine] = []

    func append(_ text: String, color: Color? = nil, red: Bool = false, orange: Bool = false) {
      guard result.count < maxLines else { return }
      let resolved = red ? Color(nsColor: .systemRed) : orange ? Color(nsColor: .systemOrange) : color
      result.append(WidgetDetailLine(text: text, color: resolved))
    }

    if card.provider == .deepSeek {
      append(widgetDeepSeekRateText(now: entry.date, localization: localization))
      if details.balanceUnavailable {
        append(localization.t("details.balanceUnavailable"), red: true)
      }
      for breakdown in details.balanceBreakdowns {
        var pieces: [String] = []
        if breakdown.toppedUp.amount > 0 {
          pieces.append(localization.t("details.toppedUp", [money.string(from: breakdown.toppedUp)]))
        }
        if breakdown.granted.amount > 0 {
          pieces.append(localization.t("details.granted", [money.string(from: breakdown.granted)]))
        }
        if !pieces.isEmpty {
          append(pieces.joined(separator: " · "))
        }
      }
    }

    if entry.settings.showExtraCredits {
      if let extra = details.extraCredits {
        if showDollars {
          append(localization.t("details.extraCredits", [money.string(from: extra)]))
        } else {
          append(localization.t("details.extraCreditsAvailable"))
        }
      }
      if details.belowThreshold {
        append(localization.t("details.lowCredits"), orange: true)
      }
    }

    if let moat = details.moat {
      var parts = ["MOAT"]
      if showDollars, moat.savings.amount > 0 {
        parts.append(localization.t("details.moatSaved", [money.string(from: moat.savings)]))
      }
      if let end = moat.currentPeriodEnd {
        let key = moat.cancelAtPeriodEnd ? "details.moatEnds" : "details.moatRenews"
        parts.append(localization.t(key, [formatters.date(end)]))
      }
      append(parts.joined(separator: " · "))
    }

    for limit in details.spendLimits {
      var title: String
      if limit.scope == "model" {
        title = limit.modelLabel ?? localization.t("details.model")
      } else if limit.scope == "budget" {
        title = localization.t("details.budget")
      } else {
        title = localization.t("details.orgWide")
      }
      var value: String
      if showDollars {
        value = localization.t("window.of", [
          money.string(from: limit.spent),
          money.string(from: limit.limit)
        ])
      } else if limit.limit.amount > 0 {
        let spent = NSDecimalNumber(decimal: limit.spent.amount).doubleValue
        let cap = NSDecimalNumber(decimal: limit.limit.amount).doubleValue
        value = formatters.percent((spent / cap) * 100)
      } else {
        value = "-"
      }
      if let interval = limit.resetInterval, !interval.isEmpty {
        value += localization.t("period.\(interval)")
      }
      if limit.isLimited {
        value += " · \(localization.t("window.limitReached"))"
      }
      append(
        "\(title) \(value)",
        red: limit.isLimited
      )
      if let resetAt = limit.resetAt, resetAt > entry.date {
        append(localization.t("window.reset", [formatters.resetDate(resetAt, now: entry.date)]))
      }
    }

    return result
  }

  var body: some View {
    if !lines.isEmpty {
      VStack(alignment: .leading, spacing: 2) {
        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
          Text(line.text)
            .font(.system(size: 7.5))
            .foregroundStyle(line.color ?? Color(nsColor: .secondaryLabelColor))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.65)
        }
      }
    }
  }
}

struct WidgetDetailLine {
  let text: String
  let color: Color?
}

@MainActor
@ViewBuilder
func widgetFocusTitle(window: UsageWindow, presentation: UsagePresentation, size: CGFloat) -> some View {
  let isMoney: Bool = {
    if case .money = window.value { return true }
    return false
  }()
  let showsBigStatus = !isMoney && window.level != .normal
  if isMoney {
    presentation.styledValue(window)
      .font(.system(size: size))
      .monospacedDigit()
      .lineLimit(1)
      .minimumScaleFactor(0.65)
  } else if showsBigStatus {
    let key = window.level == .reached ? "window.limitReached" : "window.almostAtLimit"
    Text(presentation.localization.t(key))
      .font(.system(size: size * 0.82, weight: .semibold))
      .foregroundStyle(presentation.color(for: window.level))
      .lineLimit(1)
      .minimumScaleFactor(0.7)
  } else {
    Text(presentation.plainValue(window))
      .font(.system(size: size, weight: .semibold))
      .monospacedDigit()
      .lineLimit(1)
      .minimumScaleFactor(0.7)
  }
}

private func widgetFocusShowsBigStatus(_ window: UsageWindow) -> Bool {
  if case .money = window.value { return false }
  return window.level != .normal
}

// MARK: - Cards style

struct WidgetCardsView: View {
  let entry: WidgetEntry
  let cards: [ProviderCardState]
  let family: WidgetFamily

  @ViewBuilder
  var body: some View {
    if family == .systemSmall {
      VStack(alignment: .leading, spacing: 6) {
        ForEach(Array(cards.enumerated()), id: \.element.provider) { index, card in
          if index > 0 {
            Divider().opacity(0.6)
          }
          WidgetCardsSummaryRow(card: card, entry: entry)
        }
        Spacer(minLength: 0)
      }
    } else {
      VStack(alignment: .leading, spacing: family == .systemMedium ? 6 : 8) {
        ForEach(Array(cards.enumerated()), id: \.element.provider) { index, card in
          if index > 0 {
            Divider().opacity(0.6)
          }
          WidgetCardsSection(card: card, entry: entry, family: family)
        }
      }
    }
  }
}

struct WidgetCardsSummaryRow: View {
  let card: ProviderCardState
  let entry: WidgetEntry

  var body: some View {
    let presentation = widgetPresentation(for: card, entry: entry)
    HStack(alignment: .firstTextBaseline, spacing: 4) {
      Text(entry.localization.t(card.provider.nameKey))
        .font(.system(size: 10.5, weight: .semibold))
        .lineLimit(1)
      Spacer(minLength: 2)
      if let snapshot = card.snapshot, let focus = snapshot.focusWindow {
        VStack(alignment: .trailing, spacing: 1) {
          Text(presentation.label(focus).uppercased())
            .font(.system(size: 7, weight: .medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
          presentation.styledValue(focus)
            .font(.system(size: 10.5))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.65)
        }
      } else if let message = widgetStateText(for: card, entry: entry) {
        Text(message)
          .font(.system(size: 8))
          .foregroundStyle(.secondary)
          .lineLimit(2)
          .multilineTextAlignment(.trailing)
      }
    }
  }
}

struct WidgetCardsSection: View {
  let card: ProviderCardState
  let entry: WidgetEntry
  let family: WidgetFamily

  var body: some View {
    let presentation = widgetPresentation(for: card, entry: entry)
    VStack(alignment: .leading, spacing: 4) {
      WidgetProviderHeader(card: card, entry: entry, fontSize: 10.5)
      if let snapshot = card.snapshot {
        if family == .systemMedium, let focus = snapshot.focusWindow {
          WidgetCompactUsageRow(window: focus, presentation: presentation, showFooter: false)
        } else {
          ForEach(snapshot.windows) { window in
            WidgetCompactUsageRow(
              window: window,
              presentation: presentation,
              showFooter: family == .systemLarge
            )
          }
        }
        WidgetProviderDetailsView(card: card, entry: entry, maxLines: family == .systemMedium ? 2 : 4)
        WidgetStateLineView(card: card, entry: entry)
      } else {
        WidgetStateLineView(card: card, entry: entry)
      }
    }
  }
}

struct WidgetCompactUsageRow: View {
  let window: UsageWindow
  let presentation: UsagePresentation
  let showFooter: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(alignment: .firstTextBaseline, spacing: 5) {
        Text(presentation.label(window))
          .font(.system(size: 8))
          .foregroundStyle(.secondary)
          .lineLimit(1)
        Spacer(minLength: 2)
        presentation.styledValue(window)
          .font(.system(size: 10.5))
          .monospacedDigit()
          .lineLimit(1)
          .minimumScaleFactor(0.65)
      }
      if let fraction = window.barFraction, fraction.isFinite {
        WidgetBar(
          fraction: fraction,
          color: presentation.color(for: window.level),
          height: 3
        )
      }
      if showFooter {
        let footer = presentation.footerText(window)
        if !footer.isEmpty {
          Text(footer)
            .font(.system(size: 7))
            .foregroundStyle(presentation.footerColor(window))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
      }
    }
  }
}

// MARK: - Dense style

struct WidgetDenseView: View {
  let entry: WidgetEntry
  let cards: [ProviderCardState]
  let family: WidgetFamily

  @ViewBuilder
  var body: some View {
    if family == .systemSmall {
      VStack(alignment: .leading, spacing: 8) {
        ForEach(cards, id: \.provider) { card in
          let presentation = widgetPresentation(for: card, entry: entry)
          VStack(alignment: .leading, spacing: 2) {
            WidgetProviderHeader(card: card, entry: entry, fontSize: 10)
            if let snapshot = card.snapshot, let focus = snapshot.focusWindow {
              HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(presentation.label(focus).uppercased())
                  .font(.system(size: 7))
                  .foregroundStyle(.secondary)
                  .lineLimit(1)
                Spacer(minLength: 2)
                presentation.styledValue(focus)
                  .font(.system(size: 10.5))
                  .monospacedDigit()
                  .lineLimit(1)
                  .minimumScaleFactor(0.65)
              }
            } else {
              WidgetStateLineView(card: card, entry: entry)
            }
          }
        }
        Spacer(minLength: 0)
      }
    } else {
      VStack(alignment: .leading, spacing: family == .systemMedium ? 5 : 7) {
        ForEach(Array(cards.enumerated()), id: \.element.provider) { index, card in
          if index > 0 {
            Divider().opacity(0.55)
          }
          WidgetDenseSection(card: card, entry: entry, family: family)
        }
      }
    }
  }
}

struct WidgetDenseSection: View {
  let card: ProviderCardState
  let entry: WidgetEntry
  let family: WidgetFamily

  var body: some View {
    let presentation = widgetPresentation(for: card, entry: entry)
    VStack(alignment: .leading, spacing: 2) {
      WidgetProviderHeader(card: card, entry: entry, fontSize: 10)
      if let snapshot = card.snapshot {
        let windows: [UsageWindow] = {
          if family == .systemMedium, let focus = snapshot.focusWindow { return [focus] }
          return snapshot.windows
        }()
        ForEach(windows) { window in
          WidgetDenseRow(
            window: window,
            presentation: presentation,
            showFooter: family == .systemLarge
          )
        }
        WidgetProviderDetailsView(card: card, entry: entry, maxLines: family == .systemMedium ? 1 : 4)
        WidgetStateLineView(card: card, entry: entry)
      } else {
        WidgetStateLineView(card: card, entry: entry)
      }
    }
  }
}

struct WidgetDenseRow: View {
  let window: UsageWindow
  let presentation: UsagePresentation
  let showFooter: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      HStack(alignment: .center, spacing: 5) {
        Text(presentation.label(window))
          .font(.system(size: 7.5))
          .foregroundStyle(.secondary)
          .lineLimit(1)
          .minimumScaleFactor(0.65)
          .frame(width: 34, alignment: .leading)
        if window.isBalanceOnly || window.barFraction == nil {
          Spacer(minLength: 2)
        } else if let fraction = window.barFraction {
          WidgetBar(
            fraction: fraction,
            color: presentation.color(for: window.level),
            height: 3
          )
          .frame(width: 30)
          Spacer(minLength: 2)
        }
        presentation.styledValue(window)
          .font(.system(size: 10))
          .monospacedDigit()
          .lineLimit(1)
          .minimumScaleFactor(0.65)
        if let percent = presentation.percentText(window) {
          Text(percent)
            .font(.system(size: 8))
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
      }
      if showFooter {
        let footer = presentation.footerText(window)
        if !footer.isEmpty {
          Text(footer)
            .font(.system(size: 6.8))
            .foregroundStyle(presentation.footerColor(window))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.leading, 39)
        }
      }
    }
  }
}

// MARK: - Focus style

struct WidgetFocusView: View {
  let entry: WidgetEntry
  let cards: [ProviderCardState]
  let family: WidgetFamily

  @ViewBuilder
  var body: some View {
    if family == .systemSmall {
      if let card = cards.first {
        WidgetFocusCard(card: card, entry: entry, compact: false, large: false)
      }
    } else {
      VStack(alignment: .leading, spacing: family == .systemMedium ? 5 : 8) {
        ForEach(Array(cards.enumerated()), id: \.element.provider) { index, card in
          if index > 0 {
            Divider().opacity(0.55)
          }
          WidgetFocusCard(
            card: card,
            entry: entry,
            compact: true,
            large: family == .systemLarge
          )
        }
      }
    }
  }
}

struct WidgetFocusCard: View {
  let card: ProviderCardState
  let entry: WidgetEntry
  let compact: Bool
  let large: Bool

  var body: some View {
    let presentation = widgetPresentation(for: card, entry: entry)
    VStack(alignment: .leading, spacing: compact ? 3 : 7) {
      if compact {
        HStack(spacing: 4) {
          WidgetProviderHeader(card: card, entry: entry, fontSize: 10)
          if let snapshot = card.snapshot, let focus = snapshot.focusWindow {
            Text(presentation.label(focus).uppercased())
              .font(.system(size: 7, weight: .medium))
              .foregroundStyle(.secondary)
              .lineLimit(1)
          }
        }
      } else {
        WidgetProviderHeader(card: card, entry: entry, fontSize: 11)
      }

      if let snapshot = card.snapshot, let focus = snapshot.focusWindow {
        if compact {
          HStack(alignment: .center, spacing: 7) {
            WidgetUsageRing(
              window: focus,
              presentation: presentation,
              diameter: large ? 40 : 28,
              lineWidth: large ? 4 : 3,
              valueSize: large ? 9 : 7
            )
            VStack(alignment: .leading, spacing: 1) {
              widgetFocusTitle(window: focus, presentation: presentation, size: large ? 13.5 : 11)
              Text(
                presentation.footerText(
                  focus,
                  includeStatus: !widgetFocusShowsBigStatus(focus),
                  includePercent: false
                )
              )
              .font(.system(size: large ? 7.5 : 6.8))
              .foregroundStyle(presentation.footerColor(focus))
              .monospacedDigit()
              .lineLimit(1)
              .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
          }
          if large {
            let extras = snapshot.windows.filter { $0.id != focus.id }
            if !extras.isEmpty {
              ForEach(Array(extras.prefix(2).enumerated()), id: \.element.id) { _, window in
                WidgetCompactUsageRow(window: window, presentation: presentation, showFooter: false)
              }
            }
          }
          WidgetProviderDetailsView(card: card, entry: entry, maxLines: large ? 3 : 1)
          WidgetStateLineView(card: card, entry: entry)
        } else {
          VStack(alignment: .leading, spacing: 5) {
            Text(presentation.label(focus).uppercased())
              .font(.system(size: 7.5, weight: .medium))
              .foregroundStyle(.secondary)
            HStack(alignment: .center, spacing: 9) {
              WidgetUsageRing(
                window: focus,
                presentation: presentation,
                diameter: 54,
                lineWidth: 4.5,
                valueSize: 10
              )
              VStack(alignment: .leading, spacing: 3) {
                widgetFocusTitle(window: focus, presentation: presentation, size: 18)
                Text(
                  presentation.footerText(
                    focus,
                    includeStatus: !widgetFocusShowsBigStatus(focus),
                    includePercent: false
                  )
                )
                .font(.system(size: 8))
                .foregroundStyle(presentation.footerColor(focus))
                .monospacedDigit()
                .lineLimit(2)
                .minimumScaleFactor(0.7)
              }
              Spacer(minLength: 0)
            }
          }
          let extras = snapshot.windows.filter { $0.id != focus.id }
          if !extras.isEmpty {
            ForEach(Array(extras.prefix(2).enumerated()), id: \.element.id) { _, window in
              WidgetFocusMiniRow(window: window, presentation: presentation)
            }
          }
          WidgetProviderDetailsView(card: card, entry: entry, maxLines: 2)
          WidgetStateLineView(card: card, entry: entry)
        }
      } else {
        WidgetStateLineView(card: card, entry: entry)
      }
    }
  }
}

struct WidgetFocusMiniRow: View {
  let window: UsageWindow
  let presentation: UsagePresentation

  var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      HStack(alignment: .firstTextBaseline, spacing: 5) {
        Text(presentation.label(window))
          .font(.system(size: 8))
          .foregroundStyle(.secondary)
          .lineLimit(1)
          .frame(width: 40, alignment: .leading)
        if window.isBalanceOnly || window.barFraction == nil {
          Spacer(minLength: 2)
        } else if let fraction = window.barFraction {
          WidgetBar(
            fraction: fraction,
            color: presentation.color(for: window.level),
            height: 3
          )
        }
        presentation.styledValue(window)
          .font(.system(size: 9))
          .monospacedDigit()
          .lineLimit(1)
          .minimumScaleFactor(0.65)
        if let percent = presentation.percentText(window) {
          Text(percent)
            .font(.system(size: 7.5))
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
      }
    }
  }
}

// MARK: - Rings style

struct WidgetRingsView: View {
  let entry: WidgetEntry
  let cards: [ProviderCardState]
  let family: WidgetFamily

  @ViewBuilder
  var body: some View {
    if family == .systemSmall {
      if let card = cards.first {
        WidgetRingsCard(card: card, entry: entry, compact: false, large: false)
      }
    } else {
      VStack(alignment: .leading, spacing: family == .systemMedium ? 4 : 7) {
        ForEach(Array(cards.enumerated()), id: \.element.provider) { index, card in
          if index > 0 {
            Divider().opacity(0.55)
          }
          if family == .systemMedium {
            WidgetRingsCompactRow(card: card, entry: entry)
          } else {
            WidgetRingsCard(card: card, entry: entry, compact: true, large: true)
          }
        }
      }
    }
  }
}

struct WidgetRingsCompactRow: View {
  let card: ProviderCardState
  let entry: WidgetEntry

  var body: some View {
    let presentation = widgetPresentation(for: card, entry: entry)
    HStack(alignment: .center, spacing: 6) {
      VStack(alignment: .leading, spacing: 1) {
        WidgetProviderHeader(card: card, entry: entry, fontSize: 9.5)
        if card.provider == .deepSeek {
          Text(widgetDeepSeekRateText(now: entry.date, localization: entry.localization))
            .font(.system(size: 6.5))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
        }
      }
      .frame(width: 86, alignment: .leading)
      Spacer(minLength: 2)
      if let snapshot = card.snapshot {
        HStack(alignment: .top, spacing: 5) {
          ForEach(Array(snapshot.windows.prefix(3))) { window in
            WidgetRingItem(
              window: window,
              presentation: presentation,
              diameter: 25,
              valueSize: 6.8,
              labelSize: 6,
              showFooter: false
            )
          }
        }
      } else {
        WidgetStateLineView(card: card, entry: entry)
      }
    }
  }
}

struct WidgetRingsCard: View {
  let card: ProviderCardState
  let entry: WidgetEntry
  let compact: Bool
  let large: Bool

  var body: some View {
    let presentation = widgetPresentation(for: card, entry: entry)
    VStack(alignment: .leading, spacing: large ? 4 : 6) {
      WidgetProviderHeader(card: card, entry: entry, fontSize: large ? 10 : 11)
      if let snapshot = card.snapshot {
        let windows = Array(snapshot.windows.prefix(3))
        let diameter: CGFloat = {
          if compact { return 40 }
          if windows.count >= 3 { return 46 }
          if windows.count == 2 { return 54 }
          return 62
        }()
        let valueSize: CGFloat = compact ? 8.2 : (windows.count >= 3 ? 8.6 : 10.2)
        if compact {
          HStack(alignment: .top, spacing: 7) {
            ForEach(windows) { window in
              WidgetRingItem(
                window: window,
                presentation: presentation,
                diameter: diameter,
                valueSize: valueSize,
                labelSize: 7,
                showFooter: false
              )
            }
          }
          WidgetProviderDetailsView(card: card, entry: entry, maxLines: 3)
          WidgetStateLineView(card: card, entry: entry)
        } else {
          HStack(alignment: .top, spacing: windows.count >= 3 ? 6 : 12) {
            ForEach(windows) { window in
              WidgetRingItem(
                window: window,
                presentation: presentation,
                diameter: diameter,
                valueSize: valueSize,
                labelSize: 8,
                showFooter: false
              )
            }
          }
          .frame(maxWidth: .infinity)
          WidgetProviderDetailsView(card: card, entry: entry, maxLines: 2)
          WidgetStateLineView(card: card, entry: entry)
        }
      } else {
        WidgetStateLineView(card: card, entry: entry)
      }
    }
  }
}

struct WidgetRingItem: View {
  let window: UsageWindow
  let presentation: UsagePresentation
  let diameter: CGFloat
  let valueSize: CGFloat
  let labelSize: CGFloat
  let showFooter: Bool

  var body: some View {
    VStack(spacing: 2) {
      WidgetUsageRing(
        window: window,
        presentation: presentation,
        diameter: diameter,
        lineWidth: max(2, diameter * 0.08),
        valueSize: valueSize
      )
      Text(presentation.label(window))
        .font(.system(size: labelSize, weight: .medium))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
      if showFooter {
        let footer = [presentation.resetText(window), presentation.forecastText(window)]
          .compactMap { $0 }
          .joined(separator: " · ")
        if !footer.isEmpty {
          Text(footer)
            .font(.system(size: 6.2))
            .foregroundStyle(presentation.footerColor(window))
            .monospacedDigit()
            .lineLimit(2)
            .minimumScaleFactor(0.65)
        }
      }
    }
    .frame(width: diameter + 10)
  }
}


struct WidgetBrandBackground: View {
  var body: some View {
    LinearGradient(
      colors: [
        Color(red: 29.0 / 255.0, green: 95.0 / 255.0, blue: 115.0 / 255.0),
        Color(red: 15.0 / 255.0, green: 54.0 / 255.0, blue: 69.0 / 255.0),
        Color(red: 8.0 / 255.0, green: 30.0 / 255.0, blue: 40.0 / 255.0),
      ],
      startPoint: .topLeading,
      endPoint: .bottomTrailing
    )
  }
}
