import XCTest
@testable import BalDenteCore

final class PerformanceTests: XCTestCase {
    func testFiveYearsOfBatteryHistory() {
        let start = Date(timeIntervalSince1970: 1_600_000_000)
        let csv = (0..<1825).map { day in
            dayString(start.addingTimeInterval(Double(day) * 86400)) + ",92,\(day / 3),80"
        }.joined(separator: "\n")
        measure {
            let report = HealthHistory.Report(points: HealthHistory.parse(csv), calibrationDates: [])
            XCTAssertEqual(report.count, 1825)
            XCTAssertEqual(report.cycleChart.count, 200)
        }
    }

    func testRepeatedSettingsSearch() {
        let items = (0..<103).map { index in
            SettingsItem("Battery option \(index)", "Adjust the charge level", keywords: ["power", "limit"], page: "Settings")
        }
        let index = SettingsSearch(items)
        measure {
            for query in ["b", "ba", "bat", "battery", "charge", "charge limit", "settings", "power"] {
                XCTAssertEqual(index.rank(query: query).count, items.count)
            }
        }
    }
}
