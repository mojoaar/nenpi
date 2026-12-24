import Foundation

public enum DeepSeekRateTier: String, Sendable {
  case peak
  case offPeak
}

public enum DeepSeekRateSchedule {
  public static func tier(at date: Date, calendar: Calendar = utcCalendar) -> DeepSeekRateTier {
    let components = calendar.dateComponents([.weekday, .hour], from: date)
    guard let weekday = components.weekday, let hour = components.hour else { return .offPeak }
    let isWeekday = (2...6).contains(weekday)
    let isPeakHour = (1..<4).contains(hour) || (6..<10).contains(hour)
    return isWeekday && isPeakHour ? .peak : .offPeak
  }

  public static func nextTransition(after date: Date, calendar: Calendar = utcCalendar) -> Date? {
    let current = tier(at: date, calendar: calendar)
    guard let hour = calendar.dateInterval(of: .hour, for: date)?.start,
      let nextHour = calendar.date(byAdding: .hour, value: 1, to: hour)
    else { return nil }
    var candidate = nextHour
    while candidate.timeIntervalSince(date) < 8 * 24 * 60 * 60 {
      if tier(at: candidate, calendar: calendar) != current { return candidate }
      guard let next = calendar.date(byAdding: .hour, value: 1, to: candidate) else { return nil }
      candidate = next
    }
    return nil
  }

  public static var utcCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar
  }
}
