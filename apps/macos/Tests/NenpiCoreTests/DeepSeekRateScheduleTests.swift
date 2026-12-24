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

  @Test func nextTransitionHandlesWeekdayBoundaries() {
    // 2026-12-21 is a Monday.
    #expect(DeepSeekRateSchedule.nextTransition(after: date(year: 2026, month: 12, day: 21, hour: 0, minute: 59)) == date(year: 2026, month: 12, day: 21, hour: 1))
    #expect(DeepSeekRateSchedule.nextTransition(after: date(year: 2026, month: 12, day: 21, hour: 1)) == date(year: 2026, month: 12, day: 21, hour: 4))
    #expect(DeepSeekRateSchedule.nextTransition(after: date(year: 2026, month: 12, day: 21, hour: 2, minute: 30)) == date(year: 2026, month: 12, day: 21, hour: 4))
    #expect(DeepSeekRateSchedule.nextTransition(after: date(year: 2026, month: 12, day: 21, hour: 5, minute: 59)) == date(year: 2026, month: 12, day: 21, hour: 6))
    #expect(DeepSeekRateSchedule.nextTransition(after: date(year: 2026, month: 12, day: 21, hour: 9, minute: 59)) == date(year: 2026, month: 12, day: 21, hour: 10))
    #expect(DeepSeekRateSchedule.nextTransition(after: date(year: 2026, month: 12, day: 21, hour: 10)) == date(year: 2026, month: 12, day: 22, hour: 1))
  }

  @Test func nextTransitionJumpsAcrossWeekendAndYearEnd() {
    // 2026-12-25 is a Friday, 2026-12-28 is a Monday.
    #expect(DeepSeekRateSchedule.nextTransition(after: date(year: 2026, month: 12, day: 25, hour: 10)) == date(year: 2026, month: 12, day: 28, hour: 1))
    #expect(DeepSeekRateSchedule.nextTransition(after: date(year: 2026, month: 12, day: 26, hour: 12)) == date(year: 2026, month: 12, day: 28, hour: 1))
    #expect(DeepSeekRateSchedule.nextTransition(after: date(year: 2026, month: 12, day: 27, hour: 23)) == date(year: 2026, month: 12, day: 28, hour: 1))
    // 2026-12-31 is a Thursday, 2027-01-01 is a Friday.
    #expect(DeepSeekRateSchedule.nextTransition(after: date(year: 2026, month: 12, day: 31, hour: 23)) == date(year: 2027, month: 1, day: 1, hour: 1))
  }
}
