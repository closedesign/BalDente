@testable import BalDenteCore
import XCTest

final class HelperPolicyTests: XCTestCase {
    func testStayAwakeReleasesAtMacOSLimit() {
        // macOS holds the zone: sent as upper 100, charger on, battery no longer charging at 80%. Must let the Mac sleep.
        XCTAssertFalse(HelperPolicy.stayAwake(option: true, enabled: true, plugged: true, wantAdapter: true, charging: false, percent: 80, upper: 100))
        // Really charging toward the limit: stay awake.
        XCTAssertTrue(HelperPolicy.stayAwake(option: true, enabled: true, plugged: true, wantAdapter: true, charging: true, percent: 60, upper: 80))
        // Unknown charging state keeps the old rule.
        XCTAssertTrue(HelperPolicy.stayAwake(option: true, enabled: true, plugged: true, wantAdapter: true, charging: nil, percent: 60, upper: 80))
        XCTAssertFalse(HelperPolicy.stayAwake(option: true, enabled: true, plugged: true, wantAdapter: true, charging: true, percent: 80, upper: 80))
        XCTAssertFalse(HelperPolicy.stayAwake(option: false, enabled: true, plugged: true, wantAdapter: true, charging: true, percent: 60, upper: 80))
        XCTAssertFalse(HelperPolicy.stayAwake(option: true, enabled: true, plugged: false, wantAdapter: true, charging: true, percent: 60, upper: 80))
    }

    func testLEDHolding() {
        XCTAssertTrue(HelperPolicy.ledHolding(wantAdapter: false, charging: nil, heatHold: false))     // charger cut at the limit
        XCTAssertTrue(HelperPolicy.ledHolding(wantAdapter: true, charging: false, heatHold: false))    // macOS holding on AC
        XCTAssertFalse(HelperPolicy.ledHolding(wantAdapter: true, charging: true, heatHold: false))    // charging
        XCTAssertFalse(HelperPolicy.ledHolding(wantAdapter: true, charging: nil, heatHold: false))     // unknown: charging colour, as before
        XCTAssertFalse(HelperPolicy.ledHolding(wantAdapter: false, charging: false, heatHold: true))   // cooling, not at the limit
    }

    func testCutForSleep() {
        XCTAssertTrue(HelperPolicy.cutForSleep(option: true, taskActive: false, plugged: true, percent: 60, upper: 80, floor: 20))
        XCTAssertFalse(HelperPolicy.cutForSleep(option: true, taskActive: false, plugged: true, percent: 60, upper: 100, floor: 20)) // macOS holds / Travel
        XCTAssertFalse(HelperPolicy.cutForSleep(option: true, taskActive: true, plugged: true, percent: 60, upper: 80, floor: 20))
        XCTAssertFalse(HelperPolicy.cutForSleep(option: true, taskActive: false, plugged: true, percent: 15, upper: 80, floor: 20))
        XCTAssertFalse(HelperPolicy.cutForSleep(option: false, taskActive: false, plugged: true, percent: 60, upper: 80, floor: 20))
    }
}
