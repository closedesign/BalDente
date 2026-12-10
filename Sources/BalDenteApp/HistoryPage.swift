import BalDenteCore
import Charts
import SwiftUI

/// Battery health and cycle count over time, from the once-a-day log. The file is read only while this page is open.
struct HistoryPage: View {
    @ObservedObject var model: Model
    @State private var report = HealthHistory.Report(points: [], calibrationDates: [])
    @State private var points: [HistoryPoint] = []
    @State private var scale = HistoryScale.total
    @State private var loaded = false
    @State private var revision = 0
    @State private var reloadID = 0
    @State private var confirmReset = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if loaded {
                if points.isEmpty && report.calibrations.isEmpty {
                    SettingsGroup("Battery History") {
                        Text("No history yet. BalDente records battery health and cycles once a day while it runs.")
                    }
                } else {
                    Picker("History range", selection: $scale) {
                        ForEach(HistoryScale.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .accessibilityLabel("History range")
                    HistoryBrowser(points: points, calibrations: report.calibrations, scale: scale, revision: revision)
                        .id(scale)
                        .settingAnchor("Battery History")
                }
                MasonryLayout(minColumn: 460) {
                    advisor
                    zoneWear
                    onBatteryCard
                    if !points.isEmpty { manage }
                }
            } else {
                ProgressView().controlSize(.small)
            }
            Text("Stored in ~/Library/Application Support/BalDente/daily-log.csv.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .task(id: reloadID) { await load() }
        .onChange(of: model.calibrationDates) { reloadID += 1 }
    }

    private func load() async {
        let dates = model.calibrationDates
        let result = await Task.detached(priority: .userInitiated) {
            let csv = (try? String(contentsOf: Model.historyURL, encoding: .utf8)) ?? ""
            let points = HealthHistory.parse(csv)
            return (points, HealthHistory.Report(points: points, calibrationDates: dates))
        }.value
        guard !Task.isCancelled else { return }
        (points, report) = result
        revision += 1
        loaded = true
    }

    /// Hours this week the charger was cut while plugged in, so the Mac ran from its battery.
    private var onBatteryCard: some View {
        let days = model.batteryHold.week()
        let top = max(days.map(\.hours).max() ?? 0, 0.1)
        let total = model.batteryHold.totalHours()
        return SettingsGroup("On battery while plugged in") {
            if model.batteryHold.isEmpty {
                Text("Nothing yet. Pausing the charger at your limit runs this Mac from its battery; the hours it happens show here.")
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                Text("Last 7 days: \(total < 1 ? "under an hour" : "\(Int(total.rounded())) h"). Each hour is battery use the charger would have covered. A higher resume level or Sailing off keeps it low.")
                    .font(.callout).foregroundStyle(.secondary)
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(days, id: \.day) { d in
                        VStack(spacing: 4) {
                            Capsule().fill(Color.blue.gradient).frame(height: max(3, 54 * d.hours / top))
                            Text(d.day.formatted(.dateTime.weekday(.narrow))).font(.caption2).foregroundStyle(.secondary)
                        }.frame(maxWidth: .infinity, alignment: .bottom)
                    }
                }.frame(height: 72, alignment: .bottom)
            }
        }
    }

    /// Hours above 80% per zone this week, and the "lower it?" suggestion when one zone keeps the battery high.
    private var zoneWear: some View {
        let rows = model.zoneWear.weekly()
        let top = max(rows.first?.hours ?? 0, 1)
        return SettingsGroup("Time above 80%") {
            if rows.isEmpty {
                Text("Nothing yet. This week's hours above \(ZoneWear.threshold)% show here per zone; Top Up and Travel Mode don't count.")
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                Text("Last 7 days. A battery held high wears faster, so a zone with many hours here is worth a lower limit.")
                    .font(.callout).foregroundStyle(.secondary)
                ForEach(rows, id: \.zone) { r in
                    HStack(spacing: 10) {
                        Text(r.zone == "Default" ? "Everywhere else" : r.zone).frame(width: 120, alignment: .leading).lineLimit(1)
                        GeometryReader { g in
                            Capsule().fill(Color.orange.gradient).frame(width: max(4, g.size.width * r.hours / top))
                        }.frame(height: 8)
                        Text(r.hours < 1 ? "<1 h" : "\(Int(r.hours.rounded())) h").monospacedDigit().foregroundStyle(.secondary)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
            }
            if let s = model.wearSuggestion {
                VStack(alignment: .leading, spacing: 8) {
                    Label(s.text, systemImage: "lightbulb.fill").font(.callout).fixedSize(horizontal: false, vertical: true)
                    GlassEffectContainer(spacing: 10) {
                        HStack(spacing: 10) {
                            Button("Lower to \(WearSuggestion.newUpper)%") { model.acceptWearSuggestion() }.buttonStyle(.liquidProminent).tint(.orange)
                            Button("Not now") { model.dismissWearSuggestion() }.buttonStyle(.liquid)
                        }
                    }
                }
                .padding(.top, 4)
            }
        }
    }

    private var manage: some View {
        SettingsGroup("Manage History") {
            SettingRow("square.and.arrow.up", .blue, "Export history", "Save the daily log as a CSV file.") {
                Button("Export…") { model.exportHistory() }.buttonStyle(.liquid)
            }
            SettingRow("arrow.counterclockwise", .red, "Reset history", "Start a fresh log, for example after a battery replacement.") {
                Button("Reset…", role: .destructive) { confirmReset = true }.buttonStyle(.liquid)
            }
        }
        .confirmationDialog("Delete all battery history?", isPresented: $confirmReset) {
            Button("Delete History", role: .destructive) { model.resetHistory(); reloadID += 1 }
        } message: { Text("This can't be undone. Export first if you want a copy.") }
    }

    /// Per-Mac guidance. Cycle rating and design retention are Apple's published figures; see `BatteryAdvisor.sources`.
    private var advisor: some View {
        let tips = BatteryAdvisor.tips(profile: model.mac, cycles: model.info?.cycles ?? 0, health: model.info?.healthPercent,
                                       tempC: model.info?.tempC, upperLimit: model.target.upper,
                                       cyclesPerMonth: report.cyclesPerMonth)
        return VStack(alignment: .leading, spacing: 10) {
            Label("Battery Health Advisor", systemImage: "heart.text.square.fill").font(.system(size: 16, weight: .bold, design: .rounded))
            Text("\(model.mac.productName) · \(model.mac.modelID) · \(model.mac.appleSilicon ? "Apple silicon" : "Intel")")
                .font(.caption).foregroundStyle(.secondary)
            ForEach(tips) { t in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: t.level == .warn ? "exclamationmark.triangle.fill" : t.level == .good ? "checkmark.circle.fill" : "info.circle.fill")
                        .foregroundStyle(t.level == .warn ? Color.orange : t.level == .good ? Color.green : Color.blue)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t.title).font(.callout.weight(.semibold))
                        Text(t.detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            HStack(spacing: 10) {
                ForEach(BatteryAdvisor.sources, id: \.url) { s in
                    if let u = URL(string: s.url) { Link(s.title, destination: u).font(.caption2) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidPanel(tint: .pink, cornerRadius: 24, padding: 18)
        .settingAnchor("Battery Health Advisor")
    }

}

// Each chart page scrolls horizontally as a unit. The surrounding page keeps its native vertical scrolling.
private struct HistoryBrowser: View {
    let points: [HistoryPoint]
    let calibrations: [CalibrationEntry]
    let scale: HistoryScale
    let revision: Int
    @State private var periods: [HistoryPeriod] = []
    @State private var position: Date?
    @State private var showReadings = false

    private var currentIndex: Int? {
        periods.firstIndex { $0.start == position } ?? periods.indices.last
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let index = currentIndex {
                let period = periods[index]
                HStack {
                    Button { position = periods[index - 1].start } label: { Image(systemName: "chevron.left") }
                        .accessibilityLabel("Previous period").disabled(index == 0)
                    Text(label(period)).font(.headline).frame(maxWidth: .infinity)
                    Button { position = periods[index + 1].start } label: { Image(systemName: "chevron.right") }
                        .accessibilityLabel("Next period").disabled(index == periods.count - 1)
                }
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        ForEach(periods, id: \.start) { window in
                            HistoryPlots(period: window)
                                .padding(.horizontal, 2)
                                .containerRelativeFrame(.horizontal)
                        }
                    }.scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .defaultScrollAnchor(.trailing)
                .scrollPosition(id: $position, anchor: .center)
                .frame(height: 488)

                HistoryDetails(period: period, showReadings: $showReadings)
            }
        }
        .task(id: revision) { await regroup() }
    }

    private func regroup() async {
        let windows = await Task.detached { [points, calibrations, scale] in
            scale.periods(points: points, calibrations: calibrations)
        }.value
        guard !Task.isCancelled else { return }
        periods = windows
        if !windows.contains(where: { $0.start == position }) { position = windows.last?.start }
    }

    private func label(_ period: HistoryPeriod) -> String {
        let end = Calendar.current.date(byAdding: .day, value: -1, to: period.end) ?? period.start
        if end <= period.start { return period.start.formatted(date: .abbreviated, time: .omitted) }
        return (period.start..<end).formatted(.interval.year().month(.abbreviated).day())
    }
}

private struct HistoryDetails: View {
    let period: HistoryPeriod
    @Binding var showReadings: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            summary
            if !period.calibrations.isEmpty { calibrations }
            DisclosureGroup("Daily readings (\(period.points.count))", isExpanded: $showReadings) {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(period.points.reversed(), id: \.date) { point in
                            HStack {
                                Text(point.date.formatted(date: .abbreviated, time: .omitted))
                                Spacer()
                                Text(point.battery.map { "\($0)% charge" } ?? "Charge –")
                                Text(point.health.map { "\($0)% health" } ?? "Health –")
                                Text(point.cycles.map { "\($0) cycles" } ?? "Cycles –")
                            }.font(.callout.monospacedDigit())
                        }
                    }
                }.frame(height: min(180, CGFloat(period.points.count) * 26))
            }
        }
    }

    private var summary: some View {
        let m = HealthHistory.summary(period.points)
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 115), spacing: 12)], spacing: 12) {
            tile("Last health", m.healthNow.map { "\($0)%" } ?? "–", "heart.fill")
            tile(m.healthDays.map { "Change in \($0) day\($0 == 1 ? "" : "s")" } ?? "Health change", m.healthDelta.map { String(format: "%+d%%", $0) } ?? "–", "chart.line.downtrend.xyaxis")
            tile("To \(HealthHistory.projectionTarget)% health", m.daysToTarget.map(Self.projection) ?? "–", "calendar.badge.clock")
            tile("Cycles added", m.cyclesAdded.map { "+\($0)" } ?? "–", "arrow.triangle.2.circlepath")
        }
    }

    /// Each completed calibration with the health reading from the day before and the day after, so you can see whether it changed.
    private var calibrations: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Calibrations", systemImage: "gauge.with.dots.needle.50percent").font(.system(size: 16, weight: .bold, design: .rounded))
            ForEach(period.calibrations, id: \.date) { e in
                HStack {
                    Text(e.date.formatted(date: .abbreviated, time: .omitted)).font(.callout)
                    Spacer()
                    Text(Self.healthChange(e)).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            Text("Dashed lines on the health chart mark them. Health is measured by the battery itself, so a calibration mostly fixes the percentage, not the capacity.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidPanel(tint: .purple, cornerRadius: 24, padding: 18)
    }

    private static func healthChange(_ e: CalibrationEntry) -> String {
        switch (e.before, e.after) {
        case (let b?, let a?): return "Health \(b)% → \(a)%"
        case (let b?, nil): return "Health \(b)% before, next reading tomorrow"
        case (nil, let a?): return "Health \(a)% after"
        default: return "No health reading yet"
        }
    }

    private static func projection(_ days: Int) -> String {
        days == 0 ? "Reached" : days < 60 ? "~\(days) days" : days < 730 ? "~\(days / 30) months" : String(format: "~%.1f years", Double(days) / 365)
    }

    private func tile(_ t: String, _ v: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(t, systemImage: icon).font(.caption).foregroundStyle(.secondary)
            Text(v).font(.system(size: 20, weight: .semibold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
        .glassRim(cornerRadius: 20)
    }

}

private struct HistoryPlots: View {
    let period: HistoryPeriod
    var body: some View {
        VStack(spacing: 12) {
            chart("Battery health", "heart.fill", .red, \.health, unit: "%", marks: period.calibrations.map(\.date))
            chart("Cycle count", "arrow.triangle.2.circlepath", .blue, \.cycles, unit: "")
        }
    }

    /// A flat series would otherwise get a 0 to 200 axis and look like nothing; pad the real range instead.
    private func domain(_ v: [Int]) -> ClosedRange<Int> {
        guard let lo = v.min(), let hi = v.max() else { return 0...1 }
        let pad = max(2, (hi - lo) / 5)
        return (lo - pad)...(hi + pad)
    }

    private func chart(_ title: String, _ icon: String, _ tint: Color, _ value: KeyPath<HistoryPoint, Int?>, unit: String, marks: [Date] = []) -> some View {
        let sampled = HealthHistory.downsample(period.points.filter { $0[keyPath: value] != nil }, max: 200)
        let data = sampled.compactMap { p in p[keyPath: value].map { (p.date, $0) } }
        let yDomain = domain(data.map(\.1))
        return VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon).font(.system(size: 16, weight: .bold, design: .rounded))
            if data.isEmpty {
                Text("No readings for \(title.lowercased()).")
                    .font(.callout).foregroundStyle(.secondary).frame(height: 170, alignment: .center)
            } else {
                Chart {
                    ForEach(data, id: \.0) { d in
                        if data.count == 1 {
                            PointMark(x: .value("Date", d.0), y: .value(title, d.1)).foregroundStyle(tint)
                                .annotation(position: .trailing) { Text("\(d.1)\(unit)").font(.caption.monospacedDigit()) }
                        } else {
                            LineMark(x: .value("Date", d.0), y: .value(title, d.1)).foregroundStyle(tint).interpolationMethod(.monotone)
                            AreaMark(x: .value("Date", d.0), yStart: .value("Base", yDomain.lowerBound), yEnd: .value(title, d.1))
                                .foregroundStyle(tint.opacity(0.15)).interpolationMethod(.monotone)
                        }
                    }
                    ForEach(marks, id: \.self) { m in
                        RuleMark(x: .value("Calibrated", m)).foregroundStyle(.purple.opacity(0.7)).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    }
                }
                .chartXScale(domain: period.start...period.end)
                .chartYScale(domain: yDomain)
                .frame(height: 170)
                .clipped()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidPanel(tint: tint, cornerRadius: 24, padding: 18)
    }
}
