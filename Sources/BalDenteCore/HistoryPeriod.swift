import Foundation

public enum HistoryScale: String, CaseIterable {
    case day = "Day", week = "Week", month = "Month", yearToDate = "Year to date", total = "Total"

    /// Group the sorted daily log by local calendar boundaries. Include periods with calibration events alone.
    public func periods(points: [HistoryPoint], calibrations: [CalibrationEntry], calendar: Calendar = .current,
                        now: Date = Date()) -> [HistoryPeriod] {
        let component: Calendar.Component
        switch self {
        case .day: component = .day
        case .week: component = .weekOfYear
        case .month: component = .month
        case .yearToDate: component = .year
        case .total: component = .day
        }
        let todayEnd = calendar.dateInterval(of: .day, for: now)!.end
        let readings = points.filter { $0.date < todayEnd }
        let events = calibrations.filter { $0.date < todayEnd }
        guard let first = [readings.first?.date, events.map(\.date).min()].compactMap({ $0 }).min() else { return [] }
        if self == .total {
            let last = max(readings.last?.date ?? first, events.map(\.date).max() ?? first)
            return [HistoryPeriod(start: calendar.startOfDay(for: first), end: calendar.dateInterval(of: .day, for: last)!.end,
                                  points: readings, calibrations: events)]
        }
        func key(_ date: Date) -> Date { calendar.dateInterval(of: component, for: date)!.start }
        let grouped = Dictionary(grouping: readings) { key($0.date) }
        let markers = Dictionary(grouping: events) { key($0.date) }
        return Set(grouped.keys).union(markers.keys).sorted().map { start in
            let end = min(todayEnd, calendar.dateInterval(of: component, for: start)!.end)
            return HistoryPeriod(start: start, end: end, points: grouped[start] ?? [], calibrations: markers[start] ?? [])
        }
    }
}

public struct HistoryPeriod {
    public let start: Date
    /// Exclusive upper boundary.
    public let end: Date
    public let points: [HistoryPoint]
    public let calibrations: [CalibrationEntry]
}
