import NenpiCore
import SwiftUI

@MainActor
struct ProviderDetailsView: View {
  let provider: ProviderID
  let details: ProviderDetails
  let localization: Localization
  let formatters: Formatters
  let moneyFormatter: MoneyFormatter
  let now: Date
  let showExtraCredits: Bool
  let showDollarAmounts: Bool

  private var hasContent: Bool {
    provider == .deepSeek
      || (showExtraCredits && (details.extraCredits != nil || details.belowThreshold))
      || details.moat != nil
      || !details.spendLimits.isEmpty
  }

  var body: some View {
    if hasContent {
      VStack(alignment: .leading, spacing: 4) {
        if provider == .deepSeek {
          Text(deepSeekRateText)
            .font(.caption2)
            .foregroundStyle(.secondary)
            .help(localization.t("deepSeek.schedule"))
          if details.balanceUnavailable {
            Text(localization.t("details.balanceUnavailable"))
              .font(.caption2)
              .foregroundStyle(Color(nsColor: .systemRed))
          }
          ForEach(Array(balanceBreakdownLines.enumerated()), id: \.offset) { _, line in
            Text(line)
              .font(.caption2)
              .foregroundStyle(.secondary)
              .monospacedDigit()
              .fixedSize(horizontal: false, vertical: true)
          }
        }
        if showExtraCredits {
          if let extra = details.extraCredits {
            if showDollarAmounts {
              Text(localization.t("details.extraCredits", [moneyFormatter.string(from: extra)]))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            } else {
              Text(localization.t("details.extraCreditsAvailable"))
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
          }
          if details.belowThreshold {
            Text(localization.t("details.lowCredits"))
              .font(.caption2)
              .foregroundStyle(Color(nsColor: .systemOrange))
          }
        }
        if let moat = details.moat {
          Text(moatText(moat))
            .font(.caption2)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .fixedSize(horizontal: false, vertical: true)
        }
        ForEach(details.spendLimits) { limit in
          spendLimitRow(limit)
        }
      }
      .padding(.top, 2)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private var deepSeekRateText: String {
    let tier = DeepSeekRateSchedule.tier(at: now)
    guard let next = DeepSeekRateSchedule.nextTransition(after: now), next > now else {
      return localization.t(tier == .peak ? "deepSeek.peak" : "deepSeek.offPeak")
    }
    let countdown = UsagePresentation.durationText(
      next.timeIntervalSince(now),
      localization: localization
    )
    let key = tier == .peak ? "deepSeek.peakCountdown" : "deepSeek.offPeakCountdown"
    return localization.t(key, [countdown])
  }

  private var balanceBreakdownLines: [String] {
    details.balanceBreakdowns.compactMap { breakdown in
      var pieces: [String] = []
      if breakdown.toppedUp.amount > 0 {
        pieces.append(localization.t("details.toppedUp", [moneyFormatter.string(from: breakdown.toppedUp)]))
      }
      if breakdown.granted.amount > 0 {
        pieces.append(localization.t("details.granted", [moneyFormatter.string(from: breakdown.granted)]))
      }
      return pieces.isEmpty ? nil : pieces.joined(separator: " · ")
    }
  }

  private func moatText(_ moat: MoatStatus) -> String {
    var pieces = ["MOAT"]
    if showDollarAmounts, moat.savings.amount > 0 {
      pieces.append(localization.t("details.moatSaved", [moneyFormatter.string(from: moat.savings)]))
    }
    if let end = moat.currentPeriodEnd {
      let key = moat.cancelAtPeriodEnd ? "details.moatEnds" : "details.moatRenews"
      pieces.append(localization.t(key, [formatters.date(end)]))
    }
    return pieces.joined(separator: " · ")
  }

  private func spendLimitTitle(_ limit: SpendLimit) -> String {
    if limit.scope == "model" {
      return limit.modelLabel ?? localization.t("details.model")
    }
    if limit.scope == "budget" {
      return localization.t("details.budget")
    }
    return localization.t("details.orgWide")
  }

  private func spendLimitValue(_ limit: SpendLimit) -> String {
    var value: String
    if showDollarAmounts {
      value = localization.t("window.of", [
        moneyFormatter.string(from: limit.spent),
        moneyFormatter.string(from: limit.limit)
      ])
    } else if limit.limit.amount > 0 {
      let fraction = NSDecimalNumber(decimal: limit.spent.amount / limit.limit.amount).doubleValue
      value = formatters.percent(fraction * 100)
    } else {
      value = "-"
    }
    if let interval = limit.resetInterval {
      switch interval {
      case "daily": value += localization.t("period.daily")
      case "weekly": value += localization.t("period.weekly")
      case "monthly": value += localization.t("period.monthly")
      default: break
      }
    }
    if limit.isLimited {
      value += " · \(localization.t("window.limitReached"))"
    }
    return value
  }

  private func spendLimitRow(_ limit: SpendLimit) -> some View {
    VStack(alignment: .leading, spacing: 1) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text(spendLimitTitle(limit))
          .font(.caption2)
          .foregroundStyle(.secondary)
          .lineLimit(1)
          .minimumScaleFactor(0.75)
        Spacer(minLength: 6)
        Text(spendLimitValue(limit))
          .font(.caption2)
          .foregroundStyle(limit.isLimited ? Color(nsColor: .systemRed) : .secondary)
          .monospacedDigit()
          .lineLimit(1)
          .minimumScaleFactor(0.75)
      }
      if let resetAt = limit.resetAt, resetAt > now {
        Text(localization.t("window.reset", [formatters.resetDate(resetAt, now: now)]))
          .font(.caption2)
          .foregroundStyle(.secondary)
          .monospacedDigit()
      }
    }
  }
}
