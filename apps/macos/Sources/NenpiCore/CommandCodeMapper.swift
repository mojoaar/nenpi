import Foundation

enum CommandCodeMapper {
  static func snapshot(
    credits: Data,
    planID: String?,
    subscriptionLimit: Money?,
    billingResetAt: Date?,
    accountName: String?,
    now: Date
  ) throws -> ProviderSnapshot {
    let decoded: CreditsResponse
    do {
      decoded = try JSONDecoder().decode(CreditsResponse.self, from: credits)
    } catch {
      throw ProviderError.decode
    }

    var windows: [UsageWindow] = []
    if let five = decoded.windowLimits?.fiveHour, let used = five.used, let cap = five.cap {
      windows.append(window(id: .fiveHour, data: five, used: used, cap: cap, now: now))
    }
    if let weekly = decoded.windowLimits?.weekly, let used = weekly.used, let cap = weekly.cap {
      windows.append(window(id: .weekly, data: weekly, used: used, cap: cap, now: now))
    }
    if let remaining = decoded.credits?.monthlyCredits {
      let remainingMoney = Money(amount: remaining, currency: "USD")
      let pool = subscriptionLimit ?? CommandCodePlans.monthlyPool(for: planID ?? "")
      let value: WindowValue
      if let pool {
        let usedAmount = max(Decimal(0), pool.amount - remaining)
        value = .money(used: Money(amount: usedAmount, currency: pool.currency), cap: pool, remaining: remainingMoney)
      } else {
        value = .remainingCredits(remainingMoney)
      }
      windows.append(UsageWindow(id: .monthly, value: value, resetAt: billingResetAt, isLimited: false))
    }

    guard !windows.isEmpty else { throw ProviderError.decode }
    return ProviderSnapshot(
      provider: .commandCode,
      planName: planID.map(CommandCodePlans.displayName(for:)),
      accountName: accountName,
      windows: windows,
      updatedAt: now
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
    let windowLimits: WindowLimits?
  }

  private struct Credits: Decodable {
    let monthlyCredits: Decimal?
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
