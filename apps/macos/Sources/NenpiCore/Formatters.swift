import Foundation

struct Formatters: Sendable {
  let timeZone: TimeZone

  init(timeZone: TimeZone = .current) {
    self.timeZone = timeZone
  }

  func date(_ d: Date) -> String { format("yyyy-MM-dd", d) }
  func time(_ d: Date) -> String { format("HH:mm", d) }
  func dateTime(_ d: Date) -> String { format("yyyy-MM-dd HH:mm", d) }

  func percent(_ points: Double) -> String {
    String(format: "%.0f%%", locale: Locale(identifier: "en_US_POSIX"), points)
  }

  func resetDate(_ resetAt: Date, now: Date) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    return calendar.isDate(resetAt, inSameDayAs: now) ? time(resetAt) : dateTime(resetAt)
  }

  private func format(_ pattern: String, _ d: Date) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.timeZone = timeZone
    formatter.dateFormat = pattern
    return formatter.string(from: d)
  }
}
