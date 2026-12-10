import XCTest
@testable import BalDenteCore

final class SampleClockTests: XCTestCase {
    var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func testFirstSampleOnlyStartsClock() {
        var clock = SampleClock(), wear = ZoneWear(), hold = BatteryHold()
        XCTAssertNil(clock.sample(at: t0, active: true, zone: "Home", percent: 90, held: true, wear: &wear, hold: &hold, calendar: cal))
        XCTAssertEqual(clock.last, t0)
        XCTAssertEqual(wear, ZoneWear()); XCTAssertEqual(hold, BatteryHold())
    }

    func testSameStepGoesToBothStores() {
        var clock = SampleClock(last: t0), wear = ZoneWear(), hold = BatteryHold()
        let r = clock.sample(at: t0 + 20, active: true, zone: "Home", percent: 90, held: true, wear: &wear, hold: &hold, calendar: cal)
        XCTAssertEqual(r, SampleClock.Result(step: 20, wearChanged: true, holdChanged: true))
        XCTAssertEqual(wear.days.values.first?["Home"], 20)
        XCTAssertEqual(hold.days.values.first, 20)
        XCTAssertEqual(clock.last, t0 + 20)
    }

    func testInactiveStillAdvancesClock() {
        var clock = SampleClock(last: t0), wear = ZoneWear(), hold = BatteryHold()
        XCTAssertNil(clock.sample(at: t0 + 20, active: false, zone: "Home", percent: 90, held: true, wear: &wear, hold: &hold, calendar: cal))
        XCTAssertEqual(clock.last, t0 + 20)
        // The next active sample counts only its own 20 s, not the inactive gap.
        let r = clock.sample(at: t0 + 40, active: true, zone: "Home", percent: 90, held: false, wear: &wear, hold: &hold, calendar: cal)
        XCTAssertEqual(r, SampleClock.Result(step: 20, wearChanged: true, holdChanged: false))
    }

    func testEachStoreKeepsItsOwnRules() {
        var clock = SampleClock(last: t0), wear = ZoneWear(), hold = BatteryHold()
        // Below the wear threshold, but held: only hold changes.
        var r = clock.sample(at: t0 + 20, active: true, zone: "Home", percent: 70, held: true, wear: &wear, hold: &hold, calendar: cal)
        XCTAssertEqual(r, SampleClock.Result(step: 20, wearChanged: false, holdChanged: true))
        // A long gap (sleep) counts for neither, but the clock still moves.
        r = clock.sample(at: t0 + 20 + 3600, active: true, zone: "Home", percent: 90, held: true, wear: &wear, hold: &hold, calendar: cal)
        XCTAssertEqual(r, SampleClock.Result(step: 3600, wearChanged: false, holdChanged: false))
        XCTAssertEqual(clock.last, t0 + 3620)
    }

    func testAdvance() {
        var clock = SampleClock()
        XCTAssertNil(clock.advance(to: t0))
        XCTAssertEqual(clock.advance(to: t0 + 15), 15)
        XCTAssertEqual(clock.advance(to: t0 + 15), 0)
    }
}

final class LimitClampTests: XCTestCase {
    func testLowerFollowsUpper() {
        XCTAssertEqual(ResumeLevel.clampLower(75, upper: 80), 75)   // still below: unchanged
        XCTAssertEqual(ResumeLevel.clampLower(80, upper: 80), 75)   // equal: 5 under
        XCTAssertEqual(ResumeLevel.clampLower(90, upper: 80), 75)
        XCTAssertEqual(ResumeLevel.clampLower(50, upper: 20), 15)
        XCTAssertEqual(ResumeLevel.clampLower(20, upper: 20), 15)
        XCTAssertEqual(ResumeLevel.clampLower(9, upper: 8), 5)      // floor at 5
        XCTAssertEqual(ResumeLevel.clampLower(99, upper: 100), 99)
    }

    func testUpperFollowsLower() {
        XCTAssertEqual(ResumeLevel.clampUpper(80, lower: 75), 80)   // still above: unchanged
        XCTAssertEqual(ResumeLevel.clampUpper(80, lower: 80), 85)
        XCTAssertEqual(ResumeLevel.clampUpper(80, lower: 90), 95)
        for l in 96...99 { XCTAssertEqual(ResumeLevel.clampUpper(90, lower: l), 100, "lower \(l)") }   // cap at 100
        XCTAssertEqual(ResumeLevel.clampUpper(100, lower: 99), 100)
        XCTAssertEqual(ResumeLevel.clampUpper(20, lower: 5), 20)
    }

    func testClampedPairIsOrdered() {
        for u in 20...100 { for l in 5...99 {
            XCTAssertLessThan(ResumeLevel.clampLower(l, upper: u), u)
            let up = ResumeLevel.clampUpper(u, lower: l)
            XCTAssertGreaterThan(up, l); XCTAssertLessThanOrEqual(up, 100)
        } }
    }
}
