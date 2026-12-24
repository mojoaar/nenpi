import Charts
import NenpiCore
import SwiftUI

@MainActor
struct UsageView: View {
  let model: AppModel
  @ObservedObject var state: UsageViewModel
  var onLanguageChange: (() -> Void)?

  private struct SpendPoint: Identifiable {
    let day: Date
    let value: Double
    var id: Date { day }
  }

  var body: some View {
    let loc = model.localization
    let formatters = Formatters(timeZone: .current)
    let moneyFormatter = MoneyFormatter()
    let now = Date()
    VStack(spacing: 0) {
      header(loc: loc, formatters: formatters)
      Divider()
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          commandCodeSection(loc: loc, formatters: formatters, moneyFormatter: moneyFormatter, now: now)
          Divider()
          openCodeSection(loc: loc, formatters: formatters, moneyFormatter: moneyFormatter, now: now)
        }
        .padding(18)
      }
    }
    .frame(minWidth: 620, minHeight: 480, alignment: .topLeading)
    .background(Color(nsColor: .windowBackgroundColor))
    .onChange(of: model.language) { _, _ in onLanguageChange?() }
  }

  private func header(loc: Localization, formatters: Formatters) -> some View {
    HStack(spacing: 12) {
      Text(loc.t("usage.title"))
        .font(.headline)
      Spacer(minLength: 12)
      Picker(loc.t("usage.range"), selection: Binding(
        get: { state.range },
        set: { state.setRange($0, model: model) }
      )) {
        ForEach(OpenCodeUsageRange.allCases, id: \.self) { range in
          Text(loc.t(range.labelKey)).tag(range)
        }
      }
      .labelsHidden()
      .pickerStyle(.segmented)
      .frame(width: 220)
      .accessibilityLabel(loc.t("usage.range"))
      if let last = state.lastUpdated {
        Text(loc.t("header.updated", [formatters.time(last)]))
          .font(.caption)
          .foregroundStyle(.secondary)
          .monospacedDigit()
          .lineLimit(1)
      }
      Button {
        Task { await state.load(model: model) }
      } label: {
        Image(systemName: "arrow.clockwise")
          .font(.system(size: 12, weight: .medium))
          .frame(width: 22, height: 22)
      }
      .buttonStyle(.plain)
      .disabled(state.isBusy)
      .accessibilityLabel(loc.t("action.refresh"))
      .help(loc.t("action.refresh"))
    }
    .padding(.horizontal, 18)
    .padding(.vertical, 12)
  }

  private func commandCodeSection(
    loc: Localization,
    formatters: Formatters,
    moneyFormatter: MoneyFormatter,
    now: Date
  ) -> some View {
    let snapshot = model.store.cards.first(where: { $0.provider == .commandCode })?.snapshot
    let start = rangeStart(now: now)
    let spends = model.store.dailySpend(for: .commandCode, since: start, calendar: .current)
    return VStack(alignment: .leading, spacing: 12) {
      sectionTitle(
        title: loc.t("provider.commandCode"),
        badge: snapshot?.planName,
        account: snapshot?.accountName
      )
      if let snapshot, let monthly = snapshot.windows.first(where: { $0.id == .monthly }) {
        UsageRowView(
          window: monthly,
          localization: loc,
          formatters: formatters,
          moneyFormatter: moneyFormatter,
          now: now,
          showCountdownForecast: model.showCountdownForecast,
          showDollarAmounts: true,
          forecasts: model.store.forecast(for: .commandCode)
        )
      }
      if state.commandPeriod == nil && state.commandToday == nil {
        if state.isLoading {
          loadingRow(loc: loc)
        } else {
          Text(loc.t(model.credentialSource(for: .commandCode) == nil ? "state.missingKey" : "usage.exportUnavailable"))
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      } else {
        HStack(alignment: .top, spacing: 12) {
          summaryCard(
            title: loc.t("usage.currentPeriod"),
            summary: state.commandPeriod,
            full: true,
            loc: loc,
            formatters: formatters,
            moneyFormatter: moneyFormatter
          )
          summaryCard(
            title: loc.t("usage.today"),
            summary: state.commandToday,
            full: false,
            loc: loc,
            formatters: formatters,
            moneyFormatter: moneyFormatter
          )
        }
      }
      Text(loc.t("usage.dailySpend"))
        .font(.headline)
      if spends.isEmpty {
        Text(loc.t("usage.noHistory"))
          .font(.caption)
          .foregroundStyle(.secondary)
      } else {
        spendChart(points: spendPoints(from: spends), formatters: formatters, moneyFormatter: moneyFormatter)
      }
      Link(loc.t("usage.openCommandCode"), destination: URL(string: "https://commandcode.ai/usage")!)
        .font(.caption)
    }
  }

  private func openCodeSection(
    loc: Localization,
    formatters: Formatters,
    moneyFormatter: MoneyFormatter,
    now: Date
  ) -> some View {
    let snapshot = model.store.cards.first(where: { $0.provider == .openCodeGo })?.snapshot
    return VStack(alignment: .leading, spacing: 12) {
      sectionTitle(
        title: loc.t("provider.openCodeGo"),
        badge: model.openCodePlan.badgeText,
        account: snapshot?.accountName
      )
      if let snapshot {
        VStack(alignment: .leading, spacing: 8) {
          ForEach(snapshot.windows) { window in
            UsageRowView(
              window: window,
              localization: loc,
              formatters: formatters,
              moneyFormatter: moneyFormatter,
              now: now,
              showCountdownForecast: model.showCountdownForecast,
              showDollarAmounts: true,
              forecasts: model.store.forecast(for: .openCodeGo)
            )
          }
        }
      }
      if state.openCodeLoading && state.openCodeExport == nil {
        loadingRow(loc: loc)
      } else if let error = state.openCodeError {
        Text(errorText(error, loc: loc))
          .font(.caption)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      } else if let export = state.openCodeExport {
        if export.days.isEmpty && export.models.isEmpty {
          Text(loc.t("usage.noUsageData"))
            .font(.caption)
            .foregroundStyle(.secondary)
        } else {
          Text(loc.t("usage.dailyCost"))
            .font(.headline)
          if !export.days.isEmpty {
            spendChart(points: openCodePoints(from: export.days), formatters: formatters, moneyFormatter: moneyFormatter)
          }
          if !export.models.isEmpty {
            Text(loc.t("usage.models"))
              .font(.headline)
            modelTable(export.models, loc: loc, moneyFormatter: moneyFormatter)
          }
        }
      }
      Link(loc.t("usage.openOpenCode"), destination: URL(string: "https://opencode.ai/console/workspace")!)
        .font(.caption)
    }
  }

  private func sectionTitle(title: String, badge: String?, account: String?) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Text(title)
        .font(.title3.weight(.semibold))
      if let badge, !badge.isEmpty {
        Text(badge.uppercased())
          .font(.caption2.weight(.semibold))
          .foregroundStyle(Color.primary.opacity(0.75))
          .padding(.horizontal, 6)
          .padding(.vertical, 2)
          .background(Capsule().fill(Color.primary.opacity(0.08)))
      }
      Spacer(minLength: 8)
      if let account, !account.isEmpty {
        Text(account)
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(1)
          .truncationMode(.middle)
      }
    }
  }

  private func loadingRow(loc: Localization) -> some View {
    HStack(spacing: 8) {
      ProgressView().controlSize(.small)
      Text(loc.t("usage.loading"))
        .font(.caption)
        .foregroundStyle(.secondary)
    }
  }

  private func summaryCard(
    title: String,
    summary: CommandCodeUsageSummary?,
    full: Bool,
    loc: Localization,
    formatters: Formatters,
    moneyFormatter: MoneyFormatter
  ) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title)
        .font(.caption.weight(.semibold))
        .foregroundStyle(.secondary)
      if let summary {
        statRow(loc.t("usage.cost"), summary.totalCost.map { moneyFormatter.string(from: $0) } ?? "—")
        statRow(loc.t("usage.requests"), summary.totalCount.map(String.init) ?? "—")
        statRow(loc.t("usage.tokens"), summary.totalTokens.map(String.init) ?? "—")
        if let input = summary.totalTokensIn, let output = summary.totalTokensOut {
          Text(loc.t("usage.tokensDetail", [String(input), String(output)]))
            .font(.caption2)
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
        if full {
          statRow(loc.t("usage.averageCost"), summary.averageCost.map { moneyFormatter.string(from: $0) } ?? "—")
          statRow(loc.t("usage.successRate"), summary.successRate.map { formatters.percent($0) } ?? "—")
        }
      } else {
        Text("—")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .fill(Color(nsColor: .controlBackgroundColor))
    )
    .overlay(
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
    )
  }

  private func statRow(_ label: String, _ value: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Text(label)
        .font(.caption)
        .foregroundStyle(.secondary)
      Spacer(minLength: 8)
      Text(value)
        .font(.caption.weight(.medium))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
  }

  private func errorText(_ error: OpenCodeUsageHistoryError, loc: Localization) -> String {
    switch error {
    case .missingCredentials: return loc.t("state.missingKey")
    case .permissionDenied: return loc.t("usage.exportPermission")
    case .unauthorized: return loc.t("error.unauthorized")
    case .unavailable: return loc.t("usage.exportUnavailable")
    }
  }

  private func modelTable(_ models: [OpenCodeModelUsage], loc: Localization, moneyFormatter: MoneyFormatter) -> some View {
    Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
      GridRow {
        Text(loc.t("usage.models")).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
        Text(loc.t("usage.requests")).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
        Text(loc.t("usage.tokens")).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
        Text(loc.t("usage.cost")).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
      }
      Divider()
      ForEach(models) { item in
        GridRow {
          Text(item.model)
            .font(.caption)
            .lineLimit(1)
            .truncationMode(.middle)
            .frame(maxWidth: 240, alignment: .leading)
          Text(String(item.requests))
            .font(.caption)
            .monospacedDigit()
          Text(String(item.tokens))
            .font(.caption)
            .monospacedDigit()
          Text(moneyFormatter.string(from: item.cost))
            .font(.caption)
            .monospacedDigit()
        }
      }
    }
  }

  private func spendChart(points: [SpendPoint], formatters: Formatters, moneyFormatter: MoneyFormatter) -> some View {
    Chart(points) { point in
      BarMark(
        x: .value("Day", point.day, unit: .day),
        y: .value("Cost", point.value)
      )
      .foregroundStyle(Color.accentColor)
    }
    .frame(height: 150)
    .chartXAxis {
      AxisMarks(values: .automatic(desiredCount: 5)) { value in
        AxisGridLine()
        AxisTick()
        AxisValueLabel {
          if let date = value.as(Date.self) {
            Text(formatters.date(date)).font(.system(size: 9))
          }
        }
      }
    }

  }

  private func rangeStart(now: Date) -> Date {
    let calendar = Calendar.current
    let today = calendar.startOfDay(for: now)
    return calendar.date(byAdding: .day, value: -(state.range.days - 1), to: today) ?? today
  }

  private func spendPoints(from spends: [DailyUsageSpend]) -> [SpendPoint] {
    spends.map { spend in
      SpendPoint(day: spend.day, value: NSDecimalNumber(decimal: spend.amount.amount).doubleValue)
    }
  }

  private func openCodePoints(from days: [OpenCodeDailyCost]) -> [SpendPoint] {
    days.compactMap { item in
      guard let day = parseDay(item.day) else { return nil }
      return SpendPoint(day: day, value: NSDecimalNumber(decimal: item.cost.amount).doubleValue)
    }
  }

  private func parseDay(_ value: String) -> Date? {
    let parts = value.split(separator: "-").compactMap { Int($0) }
    guard parts.count == 3 else { return nil }
    var components = DateComponents()
    components.year = parts[0]
    components.month = parts[1]
    components.day = parts[2]
    return Calendar.current.date(from: components)
  }
}
