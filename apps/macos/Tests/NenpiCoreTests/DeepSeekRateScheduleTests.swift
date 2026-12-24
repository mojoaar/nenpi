import Foundation
import Testing
@testable import NenpiCore

struct DeepSeekRateScheduleTests {
  private var calendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar
  }

  private func date(year: Int, month: Int, day: Int, hour: Int, minute: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
  }

  @Test func weekdayPeakWindowsAndBoundaries() {
    // 2026-12-21 is a Monday.
    #expect(DeepSeekRateSchedule.tier(at: date(year: 2026, month: 12, day: 21, hour: 0, minute: 59)) == .offPeak)
    #expect(DeepSeekRateSchedule.tier(at: date(year: 2026, month: 12, day: 21, hour: 1)) == .peak)
    #expect(DeepSeekRateSchedule.tier(at: date(year: 2026, month: 12, day: 21, hour: 3, minute: 59)) == .peak)
    #expect(DeepSeekRateSchedule.tier(at: date(year: 2026, month: 12, day: 21, hour: 4)) == .offPeak)
    #expect(DeepSeekRateSchedule.tier(at: date(year: 2026, month: 12, day: 21, hour: 5, minute: 59)) == .offPeak)
    #expect(DeepSeekRateSchedule.tier(at: date(year: 2026, month: 12, day: 21, hour: 6)) == .peak)
    #expect(DeepSeekRateSchedule.tier(at: date(year: 2026, month: 12, day: 21, hour: 9, minute: 59)) == .peak)
    #expect(DeepSeekRateSchedule.tier(at: date(year: 2026, month: 12, day: 21, hour: 10)) == .offPeak)
    #expect(DeepSeekRateSchedule.tier(at: date(year: 2026, month: 12, day: 21, hour: 23, minute: 59)) == .offPeak)
  }

  @Test func weekendsAreOffPeakAllDay() {
    // 2026-12-26 Saturday, 2026-12-27 Sunday.
    for day in [26, 27] {
      #expect(DeepSeekRateSchedule.tier(at: date(year: 2026, month: 12, day: day, hour: 1)) == .offPeak)
      #expect(DeepSeekRateSchedule.tier(at: date(year: 2026, month: 12, day: day, hour: 6)) == .offPeak)
    }
  }
}
