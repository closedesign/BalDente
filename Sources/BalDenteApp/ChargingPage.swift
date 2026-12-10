import BalDenteCore
import SwiftUI

/// The Charging and Schedules pages, as cards. Charging: how the limit is held (heat, sailing, macOS limit, Low Power Mode, LED).
/// Schedules: things that happen at a time (Ready by, calendar, discharge, calibration, sleep, repeating tasks).
struct ChargingPage: View {
    enum Section { case charging, schedules }
    @ObservedObject var model: Model
    let section: Section
    @State private var sheet: ActiveSheet?
    @State private var dischargeTarget = 30.0
    @State private var calTime = Calendar.current.date(from: DateComponents(hour: 3, minute: 0)) ?? Date()

    private var status: Status? { model.status }
    private var task: TaskState? { model.task }

    var body: some View {
        let s = status?.state
        MasonryLayout(minColumn: 300, spacing: 16) {   // cards pack by height, so a short card never stretches to match a tall one
            if section == .schedules {
            card("Ready by", "alarm.fill", .orange) {
                if let cs = s?.chargeSchedule, cs.enabled {
                    Text(model.readySummary(cs)).font(.callout.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    if let next = cs.nextSlot(after: Date()) {
                        let start = next.ready.addingTimeInterval(-ChargeSchedule.leadMinutes(percent: model.percent, target: next.slot.percent) * 60)
                        Text("Next: charging starts about \(start.formatted(date: .omitted, time: .shortened)) to reach \(next.slot.percent)% by \(next.ready.formatted(date: .abbreviated, time: .shortened)).")
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text("Reach a chosen charge before you leave, then go back to your zone's limit.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Button { sheet = .readyBy } label: { pill(s?.chargeSchedule.enabled == true ? "Edit" : "Set Up", "calendar.badge.clock") }
                    .buttonStyle(.liquid).disabled(status == nil || model.calendar.enabled)
            }
            CalendarCard(model: model, cal: model.calendar)
            }
            if section == .charging {
            card("Heat Protection", "thermometer.high", .red) {
                Toggle("Pause charging when hot", isOn: Binding(get: { s?.heatProtection ?? true },
                       set: { model.cmd("heat \($0 ? "on" : "off")") })).toggleStyle(LiquidSwitchStyle(tint: .red)).disabled(status == nil)
                HeatLimitControl(value: s?.heatLimit ?? HeatLimit.defaultLimit, enabled: s?.heatProtection != false && status != nil) {
                    model.cmd("heat \(s?.heatProtection ?? true ? "on" : "off") \($0)")
                }
            }
            card("System Battery Limit (macOS)", "bolt.horizontal.fill", .green, needsHelper: false) {
                let goal = model.chargingGoal
                let role = MacChargeLimit.role(upper: goal, macLimit: model.macLimit)
                HStack(spacing: 8) {
                    Text(!model.macLimitKnown ? (model.readingMacLimit ? "Reading the macOS limit…" : "Couldn't read the macOS limit") : model.macLimit.map { "macOS limit: \($0)%" } ?? "No macOS limit set (100%)")
                        .font(.callout.weight(.semibold))
                    Spacer(minLength: 6)
                    Text("READ-ONLY")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .glassEffect(.regular, in: .capsule)
                }
                if !model.macLimitKnown {
                    EmptyView()
                } else if let p = model.macLimitPrompt {
                    // Says which step to pick; BalDente can't change macOS's setting itself.
                    VStack(alignment: .leading, spacing: 6) {
                        Label(p.message, systemImage: "exclamationmark.triangle.fill")
                            .font(.callout.weight(.semibold)).foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(MacLimitPrompt.detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                } else if role == .blocked, let m = model.macLimit {
                    Label(model.macLimitMessage ?? "macOS stops charging at \(m)% while your goal is \(goal)%.",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.caption.weight(.medium)).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                } else if role == .macOSHolds, model.task != nil {
                    // Tasks are run by BalDente's helper; macOS's own limit keeps applying underneath them.
                    Text(model.task?.kind == "discharge"
                         ? "A discharge is running, so BalDente keeps the charger off until it ends. macOS's \(model.macLimit ?? 100)% limit still applies."
                         : "A BalDente task is running. macOS's \(model.macLimit ?? 100)% limit still applies, so charging stops there even during the task.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } else if role == .macOSHolds, let m = model.macLimit {
                    Label("Matches your \(goal)% goal — macOS holds at \(m)% on AC power while BalDente monitors it.",
                          systemImage: "checkmark.circle.fill")
                        .font(.caption).foregroundStyle(.green)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(model.macLimit.map { "BalDente holds your \(goal)% limit directly (below macOS's \($0)% limit). BalDente reads this limit from System Settings › Battery and never changes it." }
                         ?? "BalDente reads macOS's built-in 80–95% limit from System Settings › Battery and never changes it. Your \(goal)% goal comes from your active zone, Top Up, Ready by, or Calibration.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Button { model.openBatterySettings() } label: { pill(MacLimitPrompt.buttonTitle, "gearshape") }
                    .buttonStyle(model.macLimitPrompt != nil ? .liquidProminent : .liquid)
                    .tint(model.macLimitPrompt != nil ? .orange : nil)
                    .help(model.macLimitPrompt.map { "Open System Settings > Battery to set macOS's charge limit to \($0.needed)%" } ?? "Open System Settings > Battery")
                    .settingAnchor("Open Battery Settings")
            }
            card("Sailing", "sailboat", .teal) {
                Toggle("Sailing", isOn: Binding(get: { model.sailing }, set: { model.config.sailing = $0 }))
                    .toggleStyle(LiquidSwitchStyle(tint: .teal))
                Text(model.sailing
                     ? "Charging resumes at each zone's own resume level, so the battery drifts down between the two numbers. This Mac can only pause charging by cutting the charger, so that drift runs it from the battery."
                     : "Off: charging resumes one point under the limit, so the charger is only cut for a moment at a time.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Toggle("Keep charging while busy", isOn: Binding(get: { s?.loadGuard ?? true },
                       set: { model.cmd("loadguard \($0 ? "on" : "off")") })).toggleStyle(LiquidSwitchStyle(tint: .teal))
                    .disabled(status == nil || model.helperOutdated).settingAnchor("Keep charging while busy")
                Text("When the Mac is busy and the battery has only just reached its limit, the charger stays on for up to \(LoadGuard.maxOvershoot) more points, so a build or export doesn't run on the battery. Needs the latest helper.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            }
            if section == .schedules {
            card("Discharge", "arrow.down.to.line", .blue) {
                Text("Drain to \(Int(dischargeTarget))% with the charger plugged in.").font(.callout).foregroundStyle(.secondary)
                LiquidSlider(value: $dischargeTarget, range: 10...90, step: 5, tint: .blue)
                Button { model.cmd("discharge \(Int(dischargeTarget))") } label: { pill("Start Discharge", "play.fill") }
                    .buttonStyle(.liquid).disabled(task != nil || status == nil)
                Toggle("Discharge automatically", isOn: Binding(get: { model.config.autoDischarge ?? false },
                       set: { model.config.autoDischarge = $0 })).toggleStyle(LiquidSwitchStyle(tint: .blue)).settingAnchor("Automatic Discharge")
                Text("When your limit drops below the battery, drain to it on its own. Skips Top Up, Travel mode and a Ready by within \(Int(AutoDischarge.readyByQuietHours)) hours.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            card("Calibration", "gauge.with.dots.needle.50percent", .purple) {
                Text("Drain to 15%, charge to 100%, rest an hour. Keeps the percentage accurate. Leave it plugged in; the Mac stays awake while it runs.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if let t = task, let progress = CalibrationProgress.text(t, percent: model.percent) {
                    Label(progress, systemImage: "gauge.with.dots.needle.50percent")
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).foregroundStyle(.purple)
                    if t.phase == "discharge", t.pausedAt == nil, let est = model.drainEstimate {
                        Text("Draining to 15% takes \(est) at the current power use.").font(.caption).foregroundStyle(.secondary)
                    }
                    if let e = CalibrationProgress.elapsedText(t) {
                        Text(e).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    if t.phase != "discharge", model.onBattery {
                        Label("Unplugged: plug the charger back in to continue.", systemImage: "bolt.slash.fill")
                            .font(.caption.weight(.semibold)).foregroundStyle(.orange)
                    }
                } else if let at = s?.calibrateAt {
                    HStack {
                        Label("Scheduled \(at.formatted(date: .abbreviated, time: .shortened))", systemImage: "moon.stars.fill")
                            .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        Spacer()
                    }
                } else {
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            Image(systemName: "moon.stars.fill").foregroundStyle(.purple)
                            DatePicker("", selection: $calTime, displayedComponents: .hourAndMinute).labelsHidden()
                            Spacer(minLength: 8)
                            Text(nextCalibrationText).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Color.purple.opacity(0.12), in: .rect(cornerRadius: 14))
                        Button {
                            let c = Calendar.current.dateComponents([.hour, .minute], from: calTime)
                            model.cmd("calibrate at \(String(format: "%02d:%02d", c.hour ?? 3, c.minute ?? 0))")
                        } label: { pill("Calibrate at this time", "moon.stars.fill").frame(maxWidth: .infinity) }
                            .buttonStyle(.liquidProminent).tint(.purple).controlSize(.large)
                            .disabled(task != nil || status == nil)
                    }
                }
                if task == nil, let est = model.drainEstimate, model.percent > CalibrationProgress.drainTarget {
                    Label("Draining from \(model.percent)% would take \(est) at the current power use.", systemImage: "hourglass")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Toggle("Calibrate overnight", isOn: Binding(get: { model.config.overnightCalibration ?? false },
                       set: { model.config.overnightCalibration = $0 })).toggleStyle(LiquidSwitchStyle(tint: .purple)).settingAnchor("Calibrate overnight")
                Text("Once a month, starts when you plug in between 10 PM and 5 AM. Cancelling it skips that night.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if task == nil, let last = CalibrationProgress.lastText(model.lastCalibration) {
                    Label(last, systemImage: "checkmark.circle").font(.caption).foregroundStyle(.secondary)
                }
                if let sc = s?.schedule, sc.enabled {
                    Label("Repeats on days \(sc.days.map(String.init).joined(separator: ", ")) at " + String(format: "%02d:%02d", sc.hour, sc.minute),
                          systemImage: "calendar").font(.caption)
                }
                GlassEffectContainer(spacing: 10) {
                    HStack(spacing: 10) {
                        if task?.kind == "calibrate" {
                            Button { model.cmd("cancel") } label: { pill("Cancel", "xmark") }.buttonStyle(.liquid)
                            if task?.pausedAt != nil {
                                Button { model.cmd("calibrate resume") } label: { pill("Resume", "play.fill") }.buttonStyle(.liquid)
                            } else {
                                Button { model.cmd("calibrate pause") } label: { pill("Pause", "pause.fill") }.buttonStyle(.liquid)
                            }
                        } else if s?.calibrateAt != nil {
                            Button { model.cmd("calibrate off") } label: { pill("Cancel", "xmark") }.buttonStyle(.liquid)
                        } else {
                            Button { model.cmd("calibrate") } label: { pill("Start Now", "play.fill") }.buttonStyle(.liquid).disabled(task != nil || status == nil)
                        }
                        Button { sheet = .schedule } label: { pill("Repeat…", "calendar") }.buttonStyle(.liquid).disabled(status == nil)
                    }
                }
            }
            }
            if section == .charging {
            card("Low Power Mode", "leaf.fill", .green) {
                Toggle("Save energy on battery", isOn: Binding(get: { s?.lowPower ?? false },
                       set: { model.setLowPowerMode($0) })).toggleStyle(LiquidSwitchStyle(tint: .green)).disabled(status == nil)
                Text("Asks macOS to reduce power use. Applies instantly.").font(.callout).foregroundStyle(.secondary)
            }
            }
            if section == .schedules {
            SleepCard(model: model).modifier(HelperLock(model: model))
            ScheduleCard(model: model).modifier(HelperLock(model: model))
            }
            if section == .charging, model.status?.ledAvailable == true { LEDCard(model: model).modifier(HelperLock(model: model)) }
        }
        .sheets(model, $sheet)
        .opensReadyBy(model, $sheet, active: section == .schedules)
    }

    /// "Tonight", "Today" or "Tomorrow": the next time the chosen clock reading occurs.
    private var nextCalibrationText: String {
        let cal = Calendar.current
        let c = cal.dateComponents([.hour, .minute], from: calTime)
        guard let next = cal.nextDate(after: Date(), matching: c, matchingPolicy: .nextTime) else { return "" }
        let hour = c.hour ?? 3
        if cal.isDateInToday(next) { return hour >= 18 || hour < 5 ? "Tonight" : "Today" }
        return cal.isDateInTomorrow(next) && hour < 5 ? "Tonight" : "Tomorrow"
    }

    private func card<C: View>(_ title: String, _ icon: String, _ tint: Color, needsHelper: Bool = true,
                               @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon).font(.system(size: 16, weight: .bold, design: .rounded))
            content()
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .liquidPanel(tint: tint, cornerRadius: 24, padding: 18)
        .settingAnchor(title)
        .modifier(HelperLock(model: model, enabled: needsHelper))
    }
}
