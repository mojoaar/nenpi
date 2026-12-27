import Foundation

private final class DateFormatCache: @unchecked Sendable {
  private struct Key: Hashable {
    let pattern: String
    let timeZone: String
  }

  private let lock = NSLock()
  private var formatters: [Key: DateFormatter] = [:]
  private var calendars: [String: Calendar] = [:]

  func string(pattern: String, timeZone: TimeZone, date: Date) -> String {
    let key = Key(pattern: pattern, timeZone: timeZone.identifier)
    lock.lock()
    defer { lock.unlock() }
    let formatter: DateFormatter
    if let cached = formatters[key] {
      formatter = cached
    } else {
      let created = DateFormatter()
      created.locale = Locale(identifier: "en_US_POSIX")
      created.calendar = Calendar(identifier: .gregorian)
      created.timeZone = timeZone
      created.dateFormat = pattern
      formatters[key] = created
      formatter = created
    }
    return formatter.string(from: date)
  }

  func isSameDay(_ lhs: Date, _ rhs: Date, timeZone: TimeZone) -> Bool {
    let key = timeZone.identifier
    lock.lock()
    defer { lock.unlock() }
    let calendar: Calendar
    if let cached = calendars[key] {
      calendar = cached
    } else {
      var created = Calendar(identifier: .gregorian)
      created.timeZone = timeZone
      calendars[key] = created
      calendar = created
    }
    return calendar.isDate(lhs, inSameDayAs: rhs)
  }
}

private let sharedDateFormatCache = DateFormatCache()

public struct Formatters: Sendable {
  public let timeZone: TimeZone

  public init(timeZone: TimeZone = .current) {
    self.timeZone = timeZone
  }

  public func date(_ d: Date) -> String { format("yyyy-MM-dd", d) }
  public func time(_ d: Date) -> String { format("HH:mm", d) }
  public func dateTime(_ d: Date) -> String { format("yyyy-MM-dd HH:mm", d) }

  public func percent(_ points: Double) -> String {
    String(format: "%.0f%%", locale: Locale(identifier: "en_US_POSIX"), points)
  }

  public func usagePercent(_ points: Double) -> String {
    String(format: "%.0f%%", locale: Locale(identifier: "en_US_POSIX"), floor(points))
  }

  public func resetDate(_ resetAt: Date, now: Date) -> String {
    sharedDateFormatCache.isSameDay(resetAt, now, timeZone: timeZone)
      ? time(resetAt)
      : dateTime(resetAt)
  }

  private func format(_ pattern: String, _ d: Date) -> String {
    sharedDateFormatCache.string(pattern: pattern, timeZone: timeZone, date: d)
  }
}
