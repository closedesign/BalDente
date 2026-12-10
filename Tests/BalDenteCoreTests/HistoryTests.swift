import XCTest
@testable import BalDenteCore

final class HistoryTests: XCTestCase {
    func testParseSkipsBadRowsAndTreatsZeroHealthAsUnknown() {
        let csv = "date,health_percent,cycles,battery_percent\n2026-10-02,0,200,70\nnonsense\n2026-10-01,93,199,80\n2026-10-03,92,,60\n"
        let p = HealthHistory.parse(csv)
        XCTAssertEqual(p.count, 3)
        XCTAssertEqual(p.map(\.health), [93, nil, 92])
        XCTAssertEqual(p.first?.cycles, 199)
        XCTAssertNil(p.last?.cycles)
    }

    func testDownsampleKeepsEnds() {
        let pts = (0..<1000).map { HistoryPoint(date: Date(timeIntervalSince1970: Double($0) * 86400), health: $0, cycles: nil, battery: nil) }
        let d = HealthHistory.downsample(pts, max: 50)
        XCTAssertEqual(d.count, 50)
        XCTAssertEqual(d.first?.health, 0); XCTAssertEqual(d.last?.health, 999)
        XCTAssertEqual(HealthHistory.downsample(Array(pts.prefix(10)), max: 50).count, 10)
    }

    func testPickSkipsEventsTooSoonToChargeFor() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let soon = now.addingTimeInterval(20 * 60), later = now.addingTimeInterval(3 * 3600)
        XCTAssertEqual(ReadyPlan.pick(starts: [later, soon], now: now, bufferMinutes: 30), later)
        XCTAssertNil(ReadyPlan.pick(starts: [soon], now: now, bufferMinutes: 30))
    }

    func testSpecSubtractsBuffer() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let start = cal.date(from: DateComponents(year: 2026, month: 10, day: 27, hour: 9, minute: 0))!   // a Tuesday
        XCTAssertEqual(ReadyPlan.spec(eventStart: start, bufferMinutes: 30, calendar: cal), "3@08:30@100")
        let early = cal.date(from: DateComponents(year: 2026, month: 10, day: 27, hour: 0, minute: 10))!
        XCTAssertEqual(ReadyPlan.spec(eventStart: early, bufferMinutes: 30, calendar: cal), "2@23:40@100")   // rolls back to Monday
    }
}
final class HistorySummaryTests: XCTestCase {
    func testDuplicateDaysCollapseAndSummaryUsesHealthDates() {
        let csv = "date,health_percent,cycles,battery_percent\n2026-10-20,,198,50\n2026-10-24,92,200,71\n2026-10-25,92,200,76\n2026-10-25,93,200,79\n"
        let pts = HealthHistory.parse(csv)
        XCTAssertEqual(pts.count, 3)
        let s = HealthHistory.summary(pts)
        XCTAssertEqual(s.healthNow, 93)
        XCTAssertEqual(s.healthDelta, 1)
        XCTAssertEqual(s.healthDays, 1)
        XCTAssertEqual(s.cyclesAdded, 2)
    }
}

final class HealthProjectionTests: XCTestCase {
    private func series(_ vals: [Int], step: Int) -> [(Date, Int)] {
        vals.enumerated().map { (Date(timeIntervalSince1970: Double($0.offset * step) * 86400), $0.element) }
    }
    func testSteadyDeclineProjects() {
        // -1 point per 10 days, now 95 -> 80 in ~150 days
        let d = HealthHistory.daysToReach(80, series([98, 97, 96, 95], step: 10))
        XCTAssertEqual(d, 150)
    }
    func testNeedsTrendAndSpan() {
        XCTAssertNil(HealthHistory.daysToReach(80, series([95, 95, 95, 95], step: 10)))
        XCTAssertNil(HealthHistory.daysToReach(80, series([97, 96, 95], step: 2)))
        XCTAssertEqual(HealthHistory.daysToReach(80, series([82, 81, 80], step: 10)), 0)
    }
}

final class HistoryReportTests: XCTestCase {
    func testSparseReadingsAndCalibrationUseFullHistory() {
        let points = (0..<601).map { day in
            HistoryPoint(date: Date(timeIntervalSince1970: Double(day) * 86400),
                         health: [1: 98, 300: 96, 599: 95][day],
                         cycles: day == 0 || day == 600 ? nil : day, battery: nil)
        }
        let report = HealthHistory.Report(points: points, calibrationDates: [points[300].date], chartLimit: 2)
        XCTAssertEqual(report.count, 601)
        XCTAssertEqual(report.summary.healthDelta, -3)
        XCTAssertEqual(report.summary.cyclesAdded, 598)
        XCTAssertEqual(report.cyclesPerMonth, 30)
        XCTAssertEqual(report.healthChart.compactMap(\.health), [98, 95])
        XCTAssertEqual(report.cycleChart.compactMap(\.cycles), [1, 599])
        XCTAssertEqual(report.calibrations.first?.before, 98)
        XCTAssertEqual(report.calibrations.first?.after, 95)
    }

    func testCivilDatesRoundTripInLocalTimeAndRejectImpossibleDays() {
        let points = HealthHistory.parse("2024-02-29,90,50,80\n2025-02-29,90,51,80\n2026-03-08,90,52,80\n2026-11-01,90,53,80")
        XCTAssertEqual(points.map { dayString($0.date) }, ["2024-02-29", "2026-03-08", "2026-11-01"])
    }

    func testCalendarSelectionKeepsSimultaneousEventsAndTargetBeyondPreview() {
        let now = Date()
        let later = now.addingTimeInterval(7200)
        let starts = [later, now.addingTimeInterval(900), later, now]
        let full = ReadyPlan.selection(starts: starts, now: now, bufferMinutes: 30)
        XCTAssertEqual(full.rows, [1, 0, 2])
        XCTAssertEqual(full.target, 0)
        let short = ReadyPlan.selection(starts: starts, now: now, bufferMinutes: 30, limit: 1)
        XCTAssertEqual(short.rows, [1])
        XCTAssertEqual(short.target, 0)
    }
}
