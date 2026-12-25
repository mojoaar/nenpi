import Foundation

public struct UsageForecast: Codable, Equatable, Sendable {
  public let projectedLimitAt: Date
  public let secondsToLimit: TimeInterval

  public init(projectedLimitAt: Date, secondsToLimit: TimeInterval) {
    self.projectedLimitAt = projectedLimitAt
    self.secondsToLimit = secondsToLimit
  }
}

public enum UsageForecastCalculator {
  public static func forecasts(
    current: ProviderSnapshot,
    previous: ProviderSnapshot?
  ) -> [WindowID: UsageForecast] {
    guard let previous, previous.provider == current.provider else { return [:] }
    let elapsed = current.updatedAt.timeIntervalSince(previous.updatedAt)
    guard elapsed > 0 else { return [:] }
    var result: [WindowID: UsageForecast] = [:]
    for window in current.windows {
      guard let old = previous.windows.first(where: { $0.id == window.id }) else { continue }
      if let forecast = forecast(current: window, previous: old, elapsed: elapsed, now: current.updatedAt) {
        result[window.id] = forecast
      }
    }
    return result
  }

  static func forecast(
    current: UsageWindow,
    previous: UsageWindow,
    elapsed: TimeInterval,
    now: Date
  ) -> UsageForecast? {
    guard !current.isLimited, let resetAt = current.resetAt, resetAt > now,
      previous.resetAt == resetAt
    else { return nil }

    let delta: Double
    let remaining: Double
    switch (previous.value, current.value) {
    case (.money(let oldUsed, _, _), .money(let newUsed, let cap, _)):
      guard let cap, cap.amount > 0 else { return nil }
      delta = decimalDouble(newUsed.amount - oldUsed.amount)
      remaining = decimalDouble(cap.amount - newUsed.amount)
    case (.percent(let oldPoints), .percent(let newPoints)):
      delta = newPoints - oldPoints
      remaining = 100 - newPoints
    default:
      return nil
    }
    guard delta.isFinite, delta > 0, remaining.isFinite, remaining > 0 else { return nil }
    let seconds = elapsed * remaining / delta
    guard seconds.isFinite, seconds > 0 else { return nil }
    let projected = now.addingTimeInterval(seconds)
    guard projected < resetAt else { return nil }
    return UsageForecast(projectedLimitAt: projected, secondsToLimit: seconds)
  }

  private static func decimalDouble(_ value: Decimal) -> Double {
    NSDecimalNumber(decimal: value).doubleValue
  }
}
