import Foundation
import XCTest
@testable import MeetHubCore

final class CalendarPlanningTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        c.firstWeekday = 2
        return c
    }
    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }
    func testMonthGridAndWeekBoundaries() {
        let grid = CalendarPlanning.monthGrid(containing: day(2026, 12, 14), calendar: calendar)
        XCTAssertEqual(grid.first, day(2026, 11, 30))
        XCTAssertEqual(grid.last, day(2027, 1, 3))
        XCTAssertEqual(grid.count, 35)
        XCTAssertEqual(CalendarPlanning.week(containing: day(2026, 12, 17), calendar: calendar).first, day(2026, 12, 14))
    }
    func testDSTAndExclusiveEnd() {
        let start = day(2026, 3, 8), end = day(2026, 3, 9)
        XCTAssertEqual(end.timeIntervalSince(start), 23 * 3600)
        XCTAssertTrue(CalendarPlanning.overlaps(day: start, start: start, end: end, calendar: calendar))
        XCTAssertFalse(CalendarPlanning.overlaps(day: end, start: start, end: end, calendar: calendar))
        XCTAssertTrue(CalendarPlanning.overlaps(day: end, start: end, end: end, calendar: calendar))
    }
    func testReminderDate() {
        let now = day(2026, 12, 14), start = now.addingTimeInterval(3600)
        XCTAssertEqual(CalendarPlanning.reminderDate(start: start, now: now, minutes: 10), start.addingTimeInterval(-600))
        XCTAssertNil(CalendarPlanning.reminderDate(start: start, now: now, minutes: 60))
        XCTAssertNil(CalendarPlanning.reminderDate(start: now, now: now, minutes: 5))
    }
}
