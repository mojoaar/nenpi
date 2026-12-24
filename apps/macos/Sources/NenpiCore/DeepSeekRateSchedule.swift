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

  public static var utcCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar
  }
}
