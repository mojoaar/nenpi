import Foundation

public enum ProviderID: String, CaseIterable, Codable, Sendable {
  case commandCode, openCodeGo
  public var nameKey: String { "provider.\(rawValue)" }
}

public struct Money: Codable, Equatable, Sendable {
  public var amount: Decimal
  public var currency: String
}

public enum WindowID: String, CaseIterable, Codable, Sendable {
  case rolling, fiveHour, weekly, monthly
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

  private func ratio(_ numerator: Decimal, _ denominator: Decimal) -> Double? {
    let value = NSDecimalNumber(decimal: numerator).doubleValue / NSDecimalNumber(decimal: denominator).doubleValue
    return value.isFinite ? value : nil
  }
}

public struct ProviderSnapshot: Codable, Equatable, Sendable {
  public let provider: ProviderID
  public let planName: String?
  public let accountName: String?
  public let windows: [UsageWindow]
  public let updatedAt: Date

  public init(
    provider: ProviderID,
    planName: String?,
    accountName: String?,
    windows: [UsageWindow],
    updatedAt: Date
  ) {
    self.provider = provider
    self.planName = planName
    self.accountName = accountName
    self.windows = windows
    self.updatedAt = updatedAt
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
