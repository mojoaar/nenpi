import Foundation

enum CommandCodeMapper {
  static func snapshot(
    credits: Data,
    planID: String?,
    subscriptionLimit: Money?,
    billingResetAt: Date?,
    accountName: String?,
    now: Date,
    orgLimits: [SpendLimit] = [],
    orgID: String? = nil,
    summary: CommandCodeUsageSummary? = nil
  ) throws -> ProviderSnapshot {
    let decoded: CreditsResponse
    do {
      decoded = try JSONDecoder().decode(CreditsResponse.self, from: credits)
    } catch {
      throw ProviderError.decode
    }

    let effectivePlanID = nonEmpty(planID) ?? nonEmpty(decoded.credits?.planId)
    var windows: [UsageWindow] = []
    if let five = decoded.windowLimits?.fiveHour, let used = five.used, let cap = five.cap {
      windows.append(window(id: .fiveHour, data: five, used: used, cap: cap, now: now))
    }
    if let weekly = decoded.windowLimits?.weekly, let used = weekly.used, let cap = weekly.cap {
      windows.append(window(id: .weekly, data: weekly, used: used, cap: cap, now: now))
    }
    if let remaining = decoded.credits?.monthlyCredits {
      let remainingMoney = Money(amount: remaining, currency: "USD")
      let value: WindowValue
      if let subscriptionLimit {
        let used = max(Decimal(0), subscriptionLimit.amount - remaining)
        value = .money(used: Money(amount: used, currency: subscriptionLimit.currency), cap: subscriptionLimit, remaining: remainingMoney)
      } else if let summaryUsed = summary?.totalMonthlyCredits, summaryUsed.amount.isFinite {
        let used = max(Decimal(0), summaryUsed.amount)
        let cap = Money(amount: used + remaining, currency: "USD")
        if cap.amount > 0 {
          value = .money(used: Money(amount: used, currency: "USD"), cap: cap, remaining: remainingMoney)
        } else {
          value = .remainingCredits(remainingMoney)
        }
      } else if let pool = CommandCodePlans.monthlyPool(for: effectivePlanID ?? "") {
        let used = max(Decimal(0), pool.amount - remaining)
        value = .money(used: Money(amount: used, currency: pool.currency), cap: pool, remaining: remainingMoney)
      } else {
        value = .remainingCredits(remainingMoney)
      }
      windows.append(UsageWindow(id: .monthly, value: value, resetAt: billingResetAt, isLimited: false))
    }

    guard !windows.isEmpty else { throw ProviderError.decode }
    let creditsData = decoded.credits
    let purchased = creditsData?.purchasedCredits.map { Money(amount: max(Decimal(0), $0), currency: "USD") }
    let free = creditsData?.freeCredits.map { Money(amount: max(Decimal(0), $0), currency: "USD") }
    let threshold = creditsData?.creditThreshold.map { Money(amount: max(Decimal(0), $0), currency: "USD") }
    let moat = moatStatus(from: decoded.moat ?? creditsData?.moat)
    let belowThreshold = creditsData?.belowThreshold ?? false
    let details: ProviderDetails? =
      purchased != nil || free != nil || belowThreshold || moat != nil || !orgLimits.isEmpty || nonEmpty(orgID) != nil
      ? ProviderDetails(
        purchasedCredits: purchased,
        freeCredits: free,
        belowThreshold: belowThreshold,
        creditThreshold: threshold,
        moat: moat,
        spendLimits: orgLimits,
        accountOrgID: nonEmpty(orgID)
      )
      : nil
    return ProviderSnapshot(
      provider: .commandCode,
      planName: effectivePlanID.map(CommandCodePlans.displayName(for:)),
      accountName: accountName,
      windows: windows,
      updatedAt: now,
      details: details
    )
  }

  private static func nonEmpty(_ value: String?) -> String? {
    guard let value else { return nil }
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }

  private static func moatStatus(from data: MoatData?) -> MoatStatus? {
    guard let data else { return nil }
    let periodEnd: Date?
    if let ms = data.currentPeriodEnd, ms.isFinite, ms > 0 {
      periodEnd = Date(timeIntervalSince1970: ms / 1000)
    } else {
      periodEnd = nil
    }
    let savings = max(Decimal(0), data.savingsTotalUsd ?? 0)
    return MoatStatus(
      interval: data.interval,
      currentPeriodEnd: periodEnd,
      cancelAtPeriodEnd: data.cancelAtPeriodEnd ?? false,
      savings: Money(amount: savings, currency: "USD")
    )
  }

  private static func window(id: WindowID, data: WindowData, used: Decimal, cap: Decimal, now: Date) -> UsageWindow {
    let resetAt = resetDate(fromMilliseconds: data.resetAt)
    let isExpired = resetAt.map { $0 <= now } ?? false
    return UsageWindow(
      id: id,
      value: .money(
        used: Money(amount: isExpired ? Decimal(0) : used, currency: "USD"),
        cap: Money(amount: cap, currency: "USD"),
        remaining: nil
      ),
      resetAt: isExpired ? nil : resetAt,
      isLimited: isExpired ? false : (data.exceeded ?? false)
    )
  }

  private static func resetDate(fromMilliseconds milliseconds: Double?) -> Date? {
    guard let milliseconds, milliseconds.isFinite, milliseconds > 0 else { return nil }
    return Date(timeIntervalSince1970: milliseconds / 1000)
  }

  private struct CreditsResponse: Decodable {
    let credits: Credits?
    let moat: MoatData?
    let windowLimits: WindowLimits?
  }

  private struct Credits: Decodable {
    let planId: String?
    let monthlyCredits: Decimal?
    let purchasedCredits: Decimal?
    let freeCredits: Decimal?
    let belowThreshold: Bool?
    let creditThreshold: Decimal?
    let moat: MoatData?

    private enum CodingKeys: String, CodingKey {
      case planId, monthlyCredits, purchasedCredits, freeCredits, belowThreshold, creditThreshold, moat
    }

    init(from decoder: Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      planId = (try? container.decodeIfPresent(String.self, forKey: .planId)) ?? nil
      monthlyCredits = (try? container.decodeIfPresent(Decimal.self, forKey: .monthlyCredits)) ?? nil
      purchasedCredits = (try? container.decodeIfPresent(Decimal.self, forKey: .purchasedCredits)) ?? nil
      freeCredits = (try? container.decodeIfPresent(Decimal.self, forKey: .freeCredits)) ?? nil
      belowThreshold = (try? container.decodeIfPresent(Bool.self, forKey: .belowThreshold)) ?? nil
      creditThreshold = (try? container.decodeIfPresent(Decimal.self, forKey: .creditThreshold)) ?? nil
      moat = (try? container.decodeIfPresent(MoatData.self, forKey: .moat)) ?? nil
    }
  }

  private struct MoatData: Decodable {
    let interval: String?
    let currentPeriodEnd: Double?
    let cancelAtPeriodEnd: Bool?
    let savingsTotalUsd: Decimal?

    private enum CodingKeys: String, CodingKey {
      case interval, currentPeriodEnd, cancelAtPeriodEnd, savingsTotalUsd
    }

    init(from decoder: Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      interval = (try? container.decodeIfPresent(String.self, forKey: .interval)) ?? nil
      currentPeriodEnd = (try? container.decodeIfPresent(Double.self, forKey: .currentPeriodEnd)) ?? nil
      cancelAtPeriodEnd = (try? container.decodeIfPresent(Bool.self, forKey: .cancelAtPeriodEnd)) ?? nil
      savingsTotalUsd = (try? container.decodeIfPresent(Decimal.self, forKey: .savingsTotalUsd)) ?? nil
    }
  }

  private struct WindowLimits: Decodable {
    let fiveHour: WindowData?
    let weekly: WindowData?

    private enum CodingKeys: String, CodingKey {
      case fiveHour, weekly
    }

    init(from decoder: Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      fiveHour = (try? container.decodeIfPresent(WindowData.self, forKey: .fiveHour)) ?? nil
      weekly = (try? container.decodeIfPresent(WindowData.self, forKey: .weekly)) ?? nil
    }
  }

  private struct WindowData: Decodable {
    let used: Decimal?
    let cap: Decimal?
    let exceeded: Bool?
    let resetAt: Double?

    private enum CodingKeys: String, CodingKey {
      case used, cap, exceeded, resetAt
    }

    init(from decoder: Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      used = (try? container.decodeIfPresent(Decimal.self, forKey: .used)) ?? nil
      cap = (try? container.decodeIfPresent(Decimal.self, forKey: .cap)) ?? nil
      exceeded = (try? container.decodeIfPresent(Bool.self, forKey: .exceeded)) ?? nil
      resetAt = (try? container.decodeIfPresent(Double.self, forKey: .resetAt)) ?? nil
    }
  }
}
