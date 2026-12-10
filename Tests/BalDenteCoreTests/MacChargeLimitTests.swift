import XCTest
@testable import BalDenteCore

final class MacChargeLimitTests: XCTestCase {
    func testRoles() {
        XCTAssertEqual(MacChargeLimit.role(upper: 80, macLimit: 80), .macOSHolds)
        XCTAssertEqual(MacChargeLimit.role(upper: 90, macLimit: 90), .macOSHolds)
        XCTAssertEqual(MacChargeLimit.role(upper: 100, macLimit: 80), .blocked)
        XCTAssertEqual(MacChargeLimit.role(upper: 85, macLimit: 80), .blocked)
        XCTAssertEqual(MacChargeLimit.role(upper: 60, macLimit: 80), .appHolds, "below macOS's minimum BalDente must cut the charger")
        XCTAssertEqual(MacChargeLimit.role(upper: 80, macLimit: nil), .appHolds)
        XCTAssertEqual(MacChargeLimit.role(upper: 80, macLimit: 77), .appHolds, "a value that isn't a macOS step is ignored")
    }

    func testMatchingZoneIsSentAsNoLimit() {
        let t = Target(label: "School", upper: 80, lower: 75, zoneID: UUID())
        let s = MacChargeLimit.sending(t, macLimit: 80)
        XCTAssertEqual(s.upper, 100); XCTAssertEqual(s.lower, 99)
        XCTAssertEqual(s.label, "School"); XCTAssertEqual(s.zoneID, t.zoneID)
        XCTAssertEqual(MacChargeLimit.sending(t, macLimit: 85), t, "a lower zone stays with BalDente")
        XCTAssertEqual(MacChargeLimit.sending(t, macLimit: nil), t)
    }

    func testNeededSetting() {
        XCTAssertEqual(MacChargeLimit.neededSetting(for: 82), 85)
        XCTAssertEqual(MacChargeLimit.neededSetting(for: 95), 95)
        XCTAssertEqual(MacChargeLimit.neededSetting(for: 100), 100)
    }

    func testReminderWording() {
        let on = ChangeEvent.macLimit(blocked: true, zone: "Travel", upper: 100, macLimit: 80)
        XCTAssertEqual(on.category, .system)
        XCTAssertTrue(on.body.contains("100%")); XCTAssertTrue(on.body.contains("Charge to Full Now"))
        XCTAssertTrue(ChangeEvent.macLimit(blocked: false, zone: "School", upper: 80, macLimit: 80).body.contains("80% goal"))
    }

    func testFreshInstallDefaultsAndOldConfigs() throws {
        XCTAssertEqual(Config().zones.map(\.upper), [80, 80, 100])
        XCTAssertEqual(try JSONDecoder().decode(Config.self, from: Data("{}".utf8)).zones.map(\.upper), [80, 80, 100])
    }

    func testParsesPmsetBattlimit() {
        let out = """
        Battery level limits:
        (
                {
                Terminated = 0;
                chargeSocLimitReason = manualChargeLimit;
                chargeSocLimitSoc = 80;
            },
                {
                Terminated = 1;
                chargeSocLimitReason = manualChargeLimit;
                chargeSocLimitSoc = 85;
            }
        )
        """
        XCTAssertEqual(MacChargeLimit.parse(out), 80)
        XCTAssertNil(MacChargeLimit.parse("Battery level limits:\n(\n)"))
        XCTAssertNil(MacChargeLimit.parse(""))
        XCTAssertNil(MacChargeLimit.parse("{ chargeSocLimitReason = other; chargeSocLimitSoc = 80;\n}"))
    }

    func testOldManualLimitCannotDisableAn80PercentZone() throws {
        let legacy = Data(#"{"defaultUpper":80,"defaultLower":79,"macLimit":80,"macLimitAuto":false}"#.utf8)
        let config = try JSONDecoder().decode(Config.self, from: legacy)
        let target = resolveZone(config, networks: [], inside: [])
        let detected = MacChargeLimit.parse("No battery level limits set")
        XCTAssertEqual(MacChargeLimit.sending(target, macLimit: detected).upper, 80)
        let encoded = String(decoding: try JSONEncoder().encode(config), as: UTF8.self)
        XCTAssertFalse(encoded.contains("macLimit"))
    }

    func testBlockedChargeGuidance() {
        XCTAssertNil(MacChargeLimit.blockMessage(upper: 100, macLimit: nil))
        XCTAssertNil(MacChargeLimit.blockMessage(upper: 80, macLimit: 80))
        XCTAssertTrue(MacChargeLimit.blockMessage(upper: 100, macLimit: 80)?.contains("Charge to Full Now") == true)
        XCTAssertTrue(MacChargeLimit.blockMessage(upper: 82, macLimit: 80)?.contains("at least 85%") == true)
    }

    func testChargingGoalAccountsForTopUpAndCalibration() {
        XCTAssertEqual(MacChargeLimit.chargingGoal(taskKind: nil, taskTarget: nil, taskPhase: nil, taskPaused: false, zoneUpper: 80), 80)
        XCTAssertEqual(MacChargeLimit.chargingGoal(taskKind: "topup", taskTarget: 95, taskPhase: "charge", taskPaused: false, zoneUpper: 80), 95)
        XCTAssertEqual(MacChargeLimit.chargingGoal(taskKind: "calibrate", taskTarget: 15, taskPhase: "discharge", taskPaused: false, zoneUpper: 80), 80)
        XCTAssertEqual(MacChargeLimit.chargingGoal(taskKind: "calibrate", taskTarget: 15, taskPhase: "charge", taskPaused: false, zoneUpper: 80), 100)
        XCTAssertEqual(MacChargeLimit.chargingGoal(taskKind: "calibrate", taskTarget: 15, taskPhase: "charge", taskPaused: true, zoneUpper: 80), 80)
        XCTAssertEqual(MacChargeLimit.chargingGoal(taskKind: "calibrate", taskTarget: 15, taskPhase: "rest", taskPaused: false, zoneUpper: 80), 80)
    }

    func testReadyPreviewWarnsWhenMacOSLimitIsBelowTheTarget() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 8))!
        let wd = cal.component(.weekday, from: now)
        var cs = ChargeSchedule(); cs.enabled = true
        cs.slots = [Slot(weekday: wd, hour: 12, minute: 0, percent: 100)]
        let p = ReadyPreview.make(cs, activeLabel: "Home", percent: 60, plugged: true, macLimit: 80, taskActive: false, now: now, calendar: cal)
        XCTAssertEqual(p?.outcome, .cappedByMacOS(limit: 80))
        XCTAssertEqual(p?.needsAttention, true)
        let ok = ReadyPreview.make(cs, activeLabel: "Home", percent: 60, plugged: true, macLimit: nil, taskActive: false, now: now, calendar: cal)
        XCTAssertNotEqual(ok?.outcome, .cappedByMacOS(limit: 80))
    }
}

final class MacLimitPromptTests: XCTestCase {
    func testBlockedNeeds100() {
        let p = MacLimitPrompt.make(zone: "Travel", upper: 100, macLimit: 80)
        XCTAssertEqual(p?.needed, 100)
        XCTAssertEqual(p?.message, "Travel needs 100%. macOS is set to 80%.")
    }
    func testNextStepUp() { XCTAssertEqual(MacLimitPrompt.make(zone: "Home", upper: 85, macLimit: 80)?.needed, 85)
        XCTAssertEqual(MacLimitPrompt.make(zone: "Home", upper: 88, macLimit: 80)?.needed, 90) }
    func testNoPromptWhenNotBlocked() {
        XCTAssertNil(MacLimitPrompt.make(zone: "Home", upper: 80, macLimit: 80))
        XCTAssertNil(MacLimitPrompt.make(zone: "Home", upper: 70, macLimit: 80))
    }
    func testNoPromptWhenMacLimitUnknown() {
        XCTAssertNil(MacLimitPrompt.make(zone: "Travel", upper: 100, macLimit: nil))
        XCTAssertNil(MacLimitPrompt.make(zone: "Travel", upper: 100, macLimit: 77))
    }
    func testKeyChangesPerZoneAndLimit() {
        let a = MacLimitPrompt.make(zone: "Travel", upper: 100, macLimit: 80)!
        let b = MacLimitPrompt.make(zone: "Travel", upper: 100, macLimit: 90)!
        let c = MacLimitPrompt.make(zone: "Work", upper: 100, macLimit: 80)!
        XCTAssertNotEqual(a.key, b.key); XCTAssertNotEqual(a.key, c.key)
        XCTAssertEqual(a.key, MacLimitPrompt.make(zone: "Travel", upper: 95, macLimit: 80)!.key)
    }
}

final class MacLimitReadTests: XCTestCase {
    let held = """
    Battery level limits:
    (
            {
            Terminated = 0;
            chargeSocLimitReason = manualChargeLimit;
            chargeSocLimitSoc = 80;
        }
    )
    """
    func testRealReportReadsTheLimit() { XCTAssertEqual(MacChargeLimit.read(held), .some(80)) }
    func testNoLimitMessageIsAReport() {
        XCTAssertEqual(MacChargeLimit.read("No battery level limits set"), .some(nil))
        XCTAssertEqual(MacChargeLimit.read("Battery level limits:\n(\n)\n"), .some(nil))
    }
    func testGarbageIsAFailedRead() {
        XCTAssertNil(MacChargeLimit.read(""))
        XCTAssertNil(MacChargeLimit.read("pmset: unknown option battlimit"))
        XCTAssertNil(MacChargeLimit.read("Battery level limits:\n(\n {\n Terminated = 0;\n chargeSocLimitReason = manualChargeLimit;\n }\n)"))
        XCTAssertNil(MacChargeLimit.read(String(held.prefix(60))))
    }
}
