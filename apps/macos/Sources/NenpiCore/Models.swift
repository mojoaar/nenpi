import Foundation

public enum ProviderID: String, CaseIterable, Codable, Sendable {
  case commandCode, openCodeGo, deepSeek
  public var nameKey: String { "provider.\(rawValue)" }
}

public struct Money: Codable, Equatable, Sendable {
  public var amount: Decimal
  public var currency: String

  public init(amount: Decimal, currency: String) {
    self.amount = amount
    self.currency = currency
  }
}

public enum WindowID: String, CaseIterable, Codable, Sendable {
  case rolling, fiveHour, weekly, monthly, balanceUSD, balanceCNY
  public var labelKey: String { "window.\(rawValue)" }
}

public enum WindowValue: Codable, Equatable, Sendable {
  case money(used: Money, cap: Money?, remaining: Money?)
  case percent(Double)
  case remainingCredits(Money)
}

public struct UsageWindow: Identifiable, Codable, Equatable, Sendable {
  public let id: WindowID
  public let value: WindowValue
  public let resetAt: Date?
  public let isLimited: Bool

  public init(id: WindowID, value: WindowValue, resetAt: Date?, isLimited: Bool) {
    self.id = id
    self.value = value
    self.resetAt = resetAt
    self.isLimited = isLimited
  }

  public var fraction: Double? {
    switch value {
    case .money(let used, let cap, _):
      guard let cap, cap.amount > 0 else { return nil }
      return ratio(used.amount, cap.amount)
    case .percent(let points):
      guard points.isFinite else { return nil }
      return points / 100
    case .remainingCredits:
      return nil
    }
  }

  public var barFraction: Double? {
    fraction.map { min(max($0, 0), 1) }
  }

  public var level: UsageLevel {
    if isLimited { return .reached }
    guard let fraction, fraction.isFinite else { return .normal }
    if fraction >= 1 { return .reached }
    if fraction >= 0.9 { return .warning }
    return .normal
  }

  public var isExceeded: Bool { level == .reached }

  public var isBalanceOnly: Bool {
    if case .remainingCredits = value { return true }
    return false
  }

  private func ratio(_ numerator: Decimal, _ denominator: Decimal) -> Double? {
    let value = NSDecimalNumber(decimal: numerator).doubleValue / NSDecimalNumber(decimal: denominator).doubleValue
    return value.isFinite ? value : nil
  }
}

public enum OpenCodePlan: String, CaseIterable, Codable, Sendable {
  case auto, go, goPlus, goTeams

  public var labelKey: String { "opencode.plan.\(rawValue)" }

  public var badgeText: String? {
    switch self {
    case .auto: return nil
    case .go: return "Go"
    case .goPlus: return "Go Plus"
    case .goTeams: return "Go Teams"
    }
  }
}

public struct MoatStatus: Codable, Equatable, Sendable {
  public let interval: String?
  public let currentPeriodEnd: Date?
  public let cancelAtPeriodEnd: Bool
  public let savings: Money

  public init(interval: String?, currentPeriodEnd: Date?, cancelAtPeriodEnd: Bool, savings: Money) {
    self.interval = interval
    self.currentPeriodEnd = currentPeriodEnd
    self.cancelAtPeriodEnd = cancelAtPeriodEnd
    self.savings = savings
  }
}

public struct SpendLimit: Codable, Equatable, Sendable, Identifiable {
  public let id: String
  public let scope: String
  public let modelLabel: String?
  public let limit: Money
  public let spent: Money
  public let isLimited: Bool
  public let resetAt: Date?
  public let resetInterval: String?

  public init(
    id: String,
    scope: String,
    modelLabel: String?,
    limit: Money,
    spent: Money,
    isLimited: Bool,
    resetAt: Date?,
    resetInterval: String?
  ) {
    self.id = id
    self.scope = scope
    self.modelLabel = modelLabel
    self.limit = limit
    self.spent = spent
    self.isLimited = isLimited
    self.resetAt = resetAt
    self.resetInterval = resetInterval
  }
}

public struct PrepaidBalanceBreakdown: Codable, Equatable, Sendable {
  public let granted: Money
  public let toppedUp: Money

  public init(granted: Money, toppedUp: Money) {
    self.granted = granted
    self.toppedUp = toppedUp
  }
}

public struct ProviderDetails: Codable, Equatable, Sendable {
  public let purchasedCredits: Money?
  public let freeCredits: Money?
  public let belowThreshold: Bool
  public let creditThreshold: Money?
  public let moat: MoatStatus?
  public let spendLimits: [SpendLimit]
  public let accountOrgID: String?
  public let balanceUnavailable: Bool
  public let balanceBreakdowns: [PrepaidBalanceBreakdown]

  public init(
    purchasedCredits: Money? = nil,
    freeCredits: Money? = nil,
    belowThreshold: Bool = false,
    creditThreshold: Money? = nil,
    moat: MoatStatus? = nil,
    spendLimits: [SpendLimit] = [],
    accountOrgID: String? = nil,
    balanceUnavailable: Bool = false,
    balanceBreakdowns: [PrepaidBalanceBreakdown] = []
  ) {
    self.purchasedCredits = purchasedCredits
    self.freeCredits = freeCredits
    self.belowThreshold = belowThreshold
    self.creditThreshold = creditThreshold
    self.moat = moat
    self.spendLimits = spendLimits
    self.accountOrgID = accountOrgID
    self.balanceUnavailable = balanceUnavailable
    self.balanceBreakdowns = balanceBreakdowns
  }

  private enum CodingKeys: String, CodingKey {
    case purchasedCredits, freeCredits, belowThreshold, creditThreshold
    case moat, spendLimits, accountOrgID, balanceUnavailable, balanceBreakdowns
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    purchasedCredits = (try? container.decodeIfPresent(Money.self, forKey: .purchasedCredits)) ?? nil
    freeCredits = (try? container.decodeIfPresent(Money.self, forKey: .freeCredits)) ?? nil
    belowThreshold = (try? container.decodeIfPresent(Bool.self, forKey: .belowThreshold)) ?? false
    creditThreshold = (try? container.decodeIfPresent(Money.self, forKey: .creditThreshold)) ?? nil
    moat = (try? container.decodeIfPresent(MoatStatus.self, forKey: .moat)) ?? nil
    spendLimits = (try? container.decodeIfPresent([SpendLimit].self, forKey: .spendLimits)) ?? []
    accountOrgID = (try? container.decodeIfPresent(String.self, forKey: .accountOrgID)) ?? nil
    balanceUnavailable = (try? container.decodeIfPresent(Bool.self, forKey: .balanceUnavailable)) ?? false
    balanceBreakdowns = (try? container.decodeIfPresent([PrepaidBalanceBreakdown].self, forKey: .balanceBreakdowns)) ?? []
  }

  public var extraCredits: Money? {
    let purchased = purchasedCredits?.amount ?? 0
    let free = freeCredits?.amount ?? 0
    let total = purchased + free
    guard total > 0 else { return nil }
    return Money(amount: total, currency: purchasedCredits?.currency ?? freeCredits?.currency ?? "USD")
  }
}

public struct ProviderSnapshot: Codable, Equatable, Sendable {
  public let provider: ProviderID
  public let planName: String?
  public let accountName: String?
  public let windows: [UsageWindow]
  public let updatedAt: Date
  public let details: ProviderDetails?

  public init(
    provider: ProviderID,
    planName: String?,
    accountName: String?,
    windows: [UsageWindow],
    updatedAt: Date,
    details: ProviderDetails? = nil
  ) {
    self.provider = provider
    self.planName = planName
    self.accountName = accountName
    self.windows = windows
    self.updatedAt = updatedAt
    self.details = details
  }
}

public enum SnapshotState: Equatable, Sendable {
  case loading
  case ok
  case stale(errorKey: String, lastSuccess: Date)
  case missingCredentials
  case failed(errorKey: String)
}

public struct ProviderCardState: Equatable, Sendable {
  public let provider: ProviderID
  public var snapshot: ProviderSnapshot?
  public var state: SnapshotState

  public init(provider: ProviderID, snapshot: ProviderSnapshot?, state: SnapshotState) {
    self.provider = provider
    self.snapshot = snapshot
    self.state = state
  }
}
