import Foundation

enum ProviderID: String, CaseIterable, Sendable {
  case commandCode, openCodeGo
  var nameKey: String { "provider.\(rawValue)" }
}

struct Money: Equatable, Sendable {
  var amount: Decimal
  var currency: String
}

enum WindowID: String, CaseIterable, Sendable {
  case rolling, fiveHour, weekly, monthly
  var labelKey: String { "window.\(rawValue)" }
}

enum WindowValue: Equatable, Sendable {
  case money(used: Money, cap: Money?, remaining: Money?)
  case percent(Double)
  case remainingCredits(Money)
}

struct UsageWindow: Identifiable, Equatable, Sendable {
  let id: WindowID
  let value: WindowValue
  let resetAt: Date?
  let isLimited: Bool

  var fraction: Double? {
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

  var barFraction: Double? {
    fraction.map { min(max($0, 0), 1) }
  }

  var level: UsageLevel {
    if isLimited { return .reached }
    guard let fraction, fraction.isFinite else { return .normal }
    if fraction >= 1 { return .reached }
    if fraction >= 0.9 { return .warning }
    return .normal
  }

  var isExceeded: Bool { level == .reached }

  private func ratio(_ numerator: Decimal, _ denominator: Decimal) -> Double? {
    let value = NSDecimalNumber(decimal: numerator).doubleValue / NSDecimalNumber(decimal: denominator).doubleValue
    return value.isFinite ? value : nil
  }
}

struct ProviderSnapshot: Equatable, Sendable {
  let provider: ProviderID
  let planName: String?
  let accountName: String?
  let windows: [UsageWindow]
  let updatedAt: Date
}

enum SnapshotState: Equatable, Sendable {
  case loading
  case ok
  case stale(errorKey: String, lastSuccess: Date)
  case missingCredentials
  case failed(errorKey: String)
}

struct ProviderCardState: Equatable, Sendable {
  let provider: ProviderID
  var snapshot: ProviderSnapshot?
  var state: SnapshotState
}
