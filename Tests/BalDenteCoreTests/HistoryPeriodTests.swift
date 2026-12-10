import XCTest
@testable import BalDenteCore

final class HistoryPeriodTests: XCTestCase {
    var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/Chicago")!
        cal.firstWeekday = 2
        return cal
    }

    func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d))!
    }

    func testAllScalesRespectCalendarBoundariesAndSingleReadings() {
        let days = [date(2024, 12, 31), date(2025, 3, 9), date(2025, 3, 10), date(2025, 4, 1)]
        let readings = days.map { HistoryPoint(date: $0, health: 90, cycles: 80, battery: 70) }
        func periods(_ scale: HistoryScale) -> [HistoryPeriod] {
            scale.periods(points: readings, calibrations: [], calendar: calendar, now: days[2])
        }
        XCTAssertEqual(periods(.day).map(\.start), Array(days.prefix(3)))
        XCTAssertEqual(periods(.day)[1].end.timeIntervalSince(days[1]), 23 * 3600)
        XCTAssertEqual(periods(.week).map(\.start), [date(2024, 12, 30), date(2025, 3, 3), days[2]])
        XCTAssertEqual(periods(.month).map { $0.points.count }, [1, 2])
        XCTAssertEqual(periods(.yearToDate).map(\.start), [date(2024, 1, 1), date(2025, 1, 1)])
        XCTAssertEqual(periods(.yearToDate).last?.end, date(2025, 3, 11))
        XCTAssertEqual(periods(.total).first?.points.count, 3)
    }

    func testCalibrationWithoutReadingAndEmptyLog() {
        let event = CalibrationEntry(date: date(2026, 1, 5), before: 92, after: 93)
        for scale in HistoryScale.allCases {
            XCTAssertTrue(scale.periods(points: [], calibrations: []).isEmpty)
            let periods = scale.periods(points: [], calibrations: [event], calendar: calendar, now: event.date)
            XCTAssertEqual(periods.first?.calibrations, [event])
            XCTAssertTrue(periods.first?.points.isEmpty == true)
        }
    }
}
