import BalDenteCore
import SwiftUI

/// The first page: ring and headline, battery facts, one-tap controls, and a pointer to every other page.
struct OverviewPage: View {
    @ObservedObject var model: Model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var statsWidth: CGFloat = 900
    private var statColumns: Int { statsWidth >= 6 * 128 ? 6 : statsWidth >= 3 * 128 ? 3 : 2 }

    private var status: Status? { model.status }
    private var task: TaskState? { model.task }
    private var s: LimiterState? { status?.state }

    var body: some View {
        VStack(alignment: .leading, spacing: 30) {
            hero
            if let msg = model.macLimitMessage {
                macLimitBanner(msg).transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
            }
            if model.status?.heatHold == true {
                coolingCard.transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
            }
            if let p = model.readyPreview {
                leavingCard(p).transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
            }
            if let h = model.holdHintText {
                holdHint(h).transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
            }
            if let sug = model.habitSuggestion {
                habitCard(sug).transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
            }
            if let ns = model.networkSuggestion {
                NetworkSuggestionView(model: model, suggestion: ns, compact: false)
                    .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
            }
            MasonryLayout(minColumn: 440, spacing: 30) {
                stats
                VStack(alignment: .leading, spacing: 12) {
                    header("Quick controls", "The things you reach for most. Open a card for the full settings.")
                    quickCards
                }
                VStack(alignment: .leading, spacing: 4) {
                    header("Zones", "Your limit follows your Wi-Fi and saved places. Tap a zone to pin it.")
                    zoneRow
                }
                recentChanges
            }
            footer
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.25), value: model.holdHintText != nil)
        .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.25), value: model.macLimitMessage != nil)
        .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.25), value: model.status?.heatHold == true)
        .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.25), value: model.readyPreview != nil)
    }

    private func header(_ title: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 22, weight: .bold, design: .rounded))
            Text(sub).font(.callout).foregroundStyle(.secondary)
        }
    }

    // MARK: Hero

    private var hero: some View {
        ViewThatFits(in: .horizontal) {
            heroLayout(horizontal: true)
            heroLayout(horizontal: false)
        }
    }

    private func heroLayout(horizontal: Bool) -> some View {
        let ring = BatteryRing(percent: model.percent, lower: model.target.lower, upper: model.target.upper,
                               caption: model.ringCaption(), tint: model.accent, size: horizontal ? 250 : 200,
                               showsResume: model.sailing,
                               onLimitsChange: model.ringEditable ? { model.setTargetLimits(upper: $0, lower: $1) } : nil)
        return AnyLayout(horizontal ? AnyLayout(HStackLayout(spacing: 40)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 20))) {
            ring.settingAnchor("Charge ring")
            VStack(alignment: .leading, spacing: 10) {
                Label(model.target.label.uppercased(), systemImage: model.topUp ? "bolt.fill" : "location.fill")
                    .font(.system(size: 11, weight: .bold, design: .rounded)).tracking(2)
                    .padding(.horizontal, 12).padding(.vertical, 6).glassEffect(.regular, in: .capsule)
                Text(model.headline).font(.system(size: 40, weight: .bold, design: .rounded)).tracking(-0.6).minimumScaleFactor(0.6).lineLimit(2)
                Text(model.subline).font(.system(.body, design: .rounded)).foregroundStyle(.secondary)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { heroButtons }
                    VStack(alignment: .leading, spacing: 10) { heroButtons }
                }
                .padding(.top, 6)
                .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.3), value: task != nil)
                if let limit = model.topUpLimit { TopUpLimitNotice(limit: limit) }
            }
            if horizontal { Spacer(minLength: 0) }
        }
    }

    @ViewBuilder private var heroButtons: some View {
        // One capsule that morphs between its two states (text and symbol swap, width springs), instead of a button and a detached icon.
        Button {
            withAnimation(reduceMotion ? nil : .spring(duration: 0.42, bounce: 0.32)) { model.toggleTopUp() }
        } label: {
            Label {
                Text(model.topUpTitle).contentTransition(.interpolate)
            } icon: {
                Image(systemName: model.topUp ? "xmark" : "bolt.fill").contentTransition(.symbolEffect(.replace))
            }
            .font(.system(.body, design: .rounded).weight(.semibold)).lineLimit(1).fixedSize()
        }
        .buttonStyle(.liquidProminent).tint(model.accent).controlSize(.large)
        .settingAnchor("Top Up")
        if task != nil {
            Button { model.cmd("cancel") } label: { heroLabel("Cancel Task", "xmark") }
                .buttonStyle(.liquid).controlSize(.large)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
        }
        Button {
            withAnimation(reduceMotion ? nil : .spring(duration: 0.36, bounce: 0.26)) { model.config.overrideZone = nil }
        } label: {
            heroLabel(model.config.overrideZone == nil ? "Automatic" : "Back to Automatic",
                      model.config.overrideZone == nil ? "checkmark.circle.fill" : "wand.and.stars")
        }
        .buttonStyle(.liquid).controlSize(.large)
        .disabled(model.config.overrideZone == nil).settingAnchor("Automatic")
    }

    private func heroLabel(_ text: String, _ icon: String) -> some View {
        Label(text, systemImage: icon).font(.system(.body, design: .rounded).weight(.semibold)).lineLimit(1).fixedSize()
            .contentTransition(.interpolate)
    }

    // MARK: Hint and suggestion

    private func macLimitBanner(_ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.macLimit.map { "macOS Charge Limit is set to \($0)%" } ?? "macOS Charge Limit active")
                    .font(.callout.weight(.semibold))
                Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button { SystemPane.open(SystemPane.battery) } label: { pill("Battery Settings…", "gearshape") }
                .buttonStyle(.liquid)
        }
        .padding(.horizontal, 16).padding(.vertical, 12).liquidPanel(tint: .orange)
    }

    /// "Holding at 50% (Home zone). Need a full battery?" with the two ways to get one. Retires after a few uses or a dismiss.
    private func holdHint(_ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "info.circle.fill").foregroundStyle(model.accent)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    // Same prominent glass as the hero's Top Up, so the two ways out of the limit read as real buttons.
                    Button { model.toggleTopUp() } label: { pill("Top Up now", "bolt.fill") }
                        .buttonStyle(.liquidProminent).tint(model.accent)
                    Button { model.openReadyBy() } label: { pill("Set Ready by", "alarm.fill") }
                        .buttonStyle(.liquidProminent).tint(.orange).disabled(model.calendar.enabled)
                    Button { model.holdHint.dismissed = true } label: { Image(systemName: "xmark").font(.callout.weight(.semibold)) }
                        .buttonStyle(.liquid(.circle))
                        .help("Don't show this again").accessibilityLabel("Dismiss hint")
                }
            }
        }
        .padding(.leading, 18).padding(.trailing, 10).padding(.vertical, 10)
        .liquidPanel(tint: model.accent, cornerRadius: 22)
        .settingAnchor("Holding hint")
    }

    /// While a heat hold is on: the last 30 minutes of battery temperature, the resume line, and when it should get there.
    private var coolingCard: some View {
        let resume = (model.status?.state.heatLimit ?? HeatLimit.defaultLimit) - 3
        return HStack(spacing: 14) {
            Image(systemName: "thermometer.medium").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Cooling down").font(.system(.headline, design: .rounded))
                Text(model.tempTrend.summary(resumeAt: resume)).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            TempSparkline(samples: model.tempTrend.samples, line: Double(resume)).frame(width: 130, height: 44)
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .liquidPanel(tint: .orange, cornerRadius: 22)
        .settingAnchor("Cooling down")
    }

    /// What the next scheduled departure will do, so a blocked or unpowered Ready by shows before it fails.
    private func leavingCard(_ p: ReadyPreview) -> some View {
        HStack(spacing: 12) {
            Image(systemName: p.needsAttention ? "exclamationmark.triangle.fill" : "alarm.fill")
                .foregroundStyle(p.needsAttention ? .orange : model.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(p.title).font(.system(.headline, design: .rounded))
                Text(p.detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button { model.openReadyBy() } label: { pill("Edit", "pencil") }.buttonStyle(.liquid).disabled(model.calendar.enabled)
        }
        .padding(.leading, 18).padding(.trailing, 10).padding(.vertical, 10)
        .liquidPanel(tint: p.needsAttention ? .orange : model.accent, cornerRadius: 22)
        .settingAnchor("Leaving soon")
    }

    private func habitCard(_ sug: HabitSuggestion) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("A charge plan for your routine", systemImage: "sparkles").font(.system(.headline, design: .rounded))
            Text(sug.question).fixedSize(horizontal: false, vertical: true)
            Text("Learned on this Mac from when you unplug. Nothing changes unless you accept; it sets up Ready by, which you can edit any time.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Button { model.acceptHabit() } label: { pill("Accept", "checkmark") }.buttonStyle(.liquidProminent).tint(.orange)
                    Button("Not now") { model.snoozeHabit() }.buttonStyle(.liquid)
                    Button("Don't suggest this again") { model.dismissHabit() }.buttonStyle(.liquid)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidPanel(tint: .orange, cornerRadius: 24, padding: 18)
        .settingAnchor("Habit suggestions")
    }

    // MARK: Recent changes

    @State private var showAllChanges = false

    private var recentChanges: some View {
        let all = model.activity.entries
        let shown = showAllChanges ? all : Array(all.prefix(6))
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                header("Recent changes", "What BalDente changed about charging, when, and why.")
                Spacer()
                if !all.isEmpty { Button("Clear") { model.clearActivity() }.buttonStyle(.liquid).controlSize(.small) }
            }
            if all.isEmpty {
                Text("Nothing yet. Zone switches, top-ups, heat pauses and helper problems will show up here.")
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { n, e in
                        if n == 0 || ActivityLog.dayHeading(e.date) != ActivityLog.dayHeading(shown[n - 1].date) {
                            Text(ActivityLog.dayHeading(e.date).uppercased()).font(.system(size: 10, weight: .bold, design: .rounded)).tracking(1.2)
                                .foregroundStyle(.secondary).padding(.top, n == 0 ? 0 : 10).padding(.bottom, 4)
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(e.date.formatted(date: .omitted, time: .shortened)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                .frame(width: 64, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.title).font(.callout.weight(.semibold))
                                if !e.detail.isEmpty { Text(e.detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                            }
                        }
                        .padding(.vertical, 5)
                    }
                    if all.count > 6 {
                        Button(showAllChanges ? "Show fewer" : "Show all \(all.count)") { showAllChanges.toggle() }
                            .buttonStyle(.link).font(.caption).padding(.top, 6)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .liquidPanel(cornerRadius: 20, padding: 16)
            }
        }
        .settingAnchor("Recent changes")
    }

    // MARK: Stats

    private var stats: some View {
        let i = model.info
        return GlassEffectContainer(spacing: 12) {
          VStack(alignment: .leading, spacing: 12) {
            // 6, 3 or 2 equal columns, so the six tiles always fill whole rows (no lone tile on a second row).
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: statColumns), spacing: 12) {
                stat("Health", i?.healthPercent.map { "\($0)%" } ?? "–", "heart.fill")
                stat("Cycles", i.map { "\($0.cycles)" } ?? "–", "arrow.triangle.2.circlepath")
                stat("Temp", (status?.tempC ?? i?.tempC).map { String(format: "%.1f°", $0) } ?? "–", "thermometer.medium")
                stat("Power", i.map { String(format: "%+.1f W", $0.watts) } ?? "–", "bolt.horizontal.fill")
                stat("Capacity", i?.maxMAh.map { "\($0) mAh" } ?? "–", "battery.100percent")
                stat("Gauge", i?.hardwarePercent.map { "\($0)%" } ?? "–", "gauge.with.needle")
                    .help("The battery's own reading of its charge. macOS shows \(model.percent)%; the two normally differ by a few points.")
            }
            if let f = i?.flow { powerFlow(f) }
          }
          .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { statsWidth = $0 }
        }
    }

    /// Where the power goes right now, as two bars: sources on the left, uses on the right. Refreshes with the 20 s status poll.
    private func powerFlow(_ f: PowerFlow) -> some View {
        let total = max(f.fromCharger + f.fromBattery, f.toMac + f.toBattery, 1)
        func bar(_ label: String, _ w: Double, _ color: Color) -> some View {
            HStack(spacing: 8) {
                Text(label).font(.caption).frame(width: 64, alignment: .leading)
                GeometryReader { g in
                    RoundedRectangle(cornerRadius: 5).fill(color.gradient).frame(width: max(2, g.size.width * w / total))
                }.frame(height: 10)
                Text(String(format: "%.1f W", w)).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 56, alignment: .trailing)
            }
        }
        return VStack(alignment: .leading, spacing: 6) {
            Label("Power flow", systemImage: "bolt.horizontal.circle.fill").font(.system(.subheadline, design: .rounded).weight(.semibold))
            Text(f.summary).font(.caption).foregroundStyle(.secondary)
            if !f.isIdle {
                if f.fromCharger >= 0.05 { bar("Charger", f.fromCharger, .orange) }
                if f.fromBattery >= 0.05 { bar("Battery", f.fromBattery, .green) }
                bar("Mac", f.toMac, .blue)
                if f.toBattery >= 0.05 { bar("To battery", f.toBattery, .green) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidPanel(cornerRadius: 20, padding: 14)
        .settingAnchor("Power flow")
    }

    private func stat(_ title: String, _ value: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon).font(.system(.caption, design: .rounded)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 21, weight: .semibold, design: .rounded)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
        .glassRim(cornerRadius: 20)
    }

    // MARK: Quick controls

    private var quickCards: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 14)], spacing: 14) {
            QuickCard("Travel mode", "airplane", .cyan,
                      model.travelUntil.map { "Holding 100% until \($0.formatted(date: .abbreviated, time: .shortened))" } ?? "Hold 100% for 24 hours, then go back",
                      action: {
                          guard model.status != nil else { return }
                          model.travelUntil = model.travelUntil == nil ? Date().addingTimeInterval(86400) : nil
                      }) {
                Toggle("", isOn: Binding(get: { model.travelUntil != nil }, set: { model.travelUntil = $0 ? Date().addingTimeInterval(86400) : nil }))
                    .labelsHidden().toggleStyle(LiquidSwitchStyle(tint: .cyan)).controlSize(.small).disabled(model.status == nil)
            }.settingAnchor("Travel mode")
            QuickCard("Ready by", "alarm.fill", .orange, readySubtitle) { model.readyByRequested = true; model.go(.schedules, focus: "Ready by") }
            QuickCard("Heat Protection", "thermometer.high", .red,
                      s?.heatProtection == false ? "Off" : "Pauses charging above \(s?.heatLimit ?? HeatLimit.defaultLimit)°C",
                      action: { model.go(.charging, focus: "Heat Protection") }) {
                Toggle("", isOn: Binding(get: { s?.heatProtection ?? true }, set: { model.cmd("heat \($0 ? "on" : "off")") }))
                    .labelsHidden().toggleStyle(LiquidSwitchStyle(tint: .red)).controlSize(.small).disabled(status == nil)
            }
            QuickCard("Low Power Mode", "leaf.fill", .green, "Reduces power use on battery",
                      action: { model.go(.charging, focus: "Low Power Mode") }) {
                Toggle("", isOn: Binding(get: { s?.lowPower ?? false }, set: { model.setLowPowerMode($0) }))
                    .labelsHidden().toggleStyle(LiquidSwitchStyle(tint: .green)).controlSize(.small).disabled(status == nil)
            }
            QuickCard("Calibration", "gauge.with.dots.needle.50percent", .purple, calibrationSubtitle) { model.go(.schedules, focus: "Calibration") }
            QuickCard("Menu bar icon", "macwindow.on.rectangle", .indigo, "Size, charging effect, what the ring shows") { model.go(.menuBar, menuBarTab: .icon) }
            QuickCard("Appearance", "paintpalette.fill", .pink, "Colors, animation, compact mode") { model.go(.settings, settingsTab: .appearance) }
        }
    }

    private var readySubtitle: String {
        guard let cs = s?.chargeSchedule, cs.enabled else { return "Not set up. Be full before you leave." }
        return model.readySummary(cs)
    }

    private var calibrationSubtitle: String {
        if let t = task, let p = CalibrationProgress.text(t, percent: model.percent) {
            return t.phase != "discharge" && model.onBattery ? "Unplugged: plug in to continue" : p
        }
        if let at = s?.calibrateAt { return "Scheduled \(at.formatted(date: .abbreviated, time: .shortened))" }
        if let sc = s?.schedule, sc.enabled { return "Repeats monthly on day \(sc.days.map(String.init).joined(separator: ", "))" }
        return CalibrationProgress.lastText(model.lastCalibration) ?? "Not scheduled"
    }

    // MARK: Zones

    private var zoneRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 20) {
                ForEach(model.config.zones) { z in
                    ZoneTile(zone: z.showing(sailing: model.sailing), active: model.target.zoneID == z.id,
                             pinned: model.config.overrideZone == z.name,
                             onSelect: { model.config.overrideZone = model.config.overrideZone == z.name ? nil : z.name },
                             onEdit: { model.go(.zones, focus: "Zones") })
                }
                DefaultTile(upper: model.config.defaultUpper,
                            lower: ResumeLevel.effective(upper: model.config.defaultUpper, lower: model.config.defaultLower, sailing: model.sailing),
                            active: model.target.zoneID == nil && model.target.label == "Default") { model.go(.zones, focus: "Everywhere else") }
            }
            .padding(.horizontal, 20).padding(.vertical, 26)
        }
        .padding(.horizontal, -20)
        .id("Zone tiles").tourAnchor("Zone tiles")
    }

    private var footer: some View {
        HStack(spacing: 14) {
            Label(model.networks.first ?? "No network detected", systemImage: "wifi")
                .font(.callout).padding(.horizontal, 12).padding(.vertical, 7).liquidPanel(cornerRadius: 99)
            if !model.locationAllowed {
                Text("Allow Location to read Wi-Fi names and use saved places; the router address is used meanwhile.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Open Settings") { model.go(.settings, settingsTab: .system, focus: "Location access") }.buttonStyle(.link).font(.caption)
            }
            Spacer()
            Menu {
                Link("Ko-fi", destination: SupportLinks.kofi)
                Link("Buy Me a Coffee", destination: SupportLinks.coffee)
            } label: { Label("Support BalDente", systemImage: "heart.fill").font(.callout) }
                .menuStyle(.borderlessButton).fixedSize().foregroundStyle(.pink)
        }
    }
}

/// A tappable summary of one setting, with an optional control (like a switch) that doesn't trigger the tap.
struct QuickCard<Trailing: View>: View {
    let title: String
    let icon: String
    let tint: Color
    let subtitle: String
    let action: () -> Void
    @ViewBuilder var trailing: Trailing
    @State private var hover = false

    init(_ title: String, _ icon: String, _ tint: Color, _ subtitle: String, action: @escaping () -> Void,
         @ViewBuilder trailing: () -> Trailing) {
        self.title = title; self.icon = icon; self.tint = tint; self.subtitle = subtitle; self.action = action; self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 12) {
            Button(action: action) {
                HStack(spacing: 12) {
                    Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 36, height: 36).background(tint.gradient, in: .rect(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.system(.body, design: .rounded).weight(.semibold)).lineLimit(1)
                        Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            trailing
            if Trailing.self == EmptyView.self {
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
        .liquidPanel(tint: hover ? tint : nil, cornerRadius: 20, padding: 14)
        .scaleEffect(hover ? 1.015 : 1.0)
        .onHover { hover = $0 }
        .animation(.spring(duration: 0.28, bounce: 0.3), value: hover)
    }
}

extension QuickCard where Trailing == EmptyView {
    init(_ title: String, _ icon: String, _ tint: Color, _ subtitle: String, action: @escaping () -> Void) {
        self.init(title, icon, tint, subtitle, action: action) { EmptyView() }
    }
}

/// "You're on “CafeNet” most Tue, Thu. Add it to a zone?" Shared by Overview and the compact layout.
struct NetworkSuggestionView: View {
    @ObservedObject var model: Model
    let suggestion: NetworkSuggestion
    let compact: Bool

    private var addMenu: some View {
        Menu("Add to Zone") {
            ForEach(model.config.zones) { z in Button(z.name) { model.addSuggestedNetwork(to: z.id) } }
            Divider()
            Button("New Zone Named “\(suggestion.network)”") { model.addSuggestedNetwork(to: nil) }
        }
        .fixedSize()
    }

    var body: some View {
        if compact {
            Section("Suggestion") {
                Text(suggestion.question())
                HStack { addMenu; Button("Not Now") { model.snoozeNetworkHint() }; Button("Not This Network") { model.dismissNetworkHint() } }
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Label("A Wi-Fi network you use often", systemImage: "wifi").font(.system(.headline, design: .rounded))
                Text(suggestion.question()).fixedSize(horizontal: false, vertical: true)
                Text("Noticed on this Mac from networks you joined that no zone has. Nothing changes unless you add it.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                GlassEffectContainer(spacing: 10) {
                    HStack(spacing: 10) {
                        addMenu.buttonStyle(.glassProminent).tint(.blue)
                        Button("Not now") { model.snoozeNetworkHint() }.buttonStyle(.liquid)
                        Button("Not this network") { model.dismissNetworkHint() }.buttonStyle(.liquid)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .liquidPanel(tint: .blue, cornerRadius: 24, padding: 18)
        }
    }
}

/// A static temperature line with a dashed "charging resumes" mark. Redrawn only when a sample arrives (every 20 s).
private struct TempSparkline: View {
    let samples: [TempTrend.Sample]
    let line: Double

    var body: some View {
        GeometryReader { g in
            let temps = samples.map(\.celsius) + [line]
            let lo = (temps.min() ?? line) - 0.3, hi = (temps.max() ?? line) + 0.3
            let t0 = samples.first?.date ?? Date(), span = max(60, samples.last.map { $0.date.timeIntervalSince(t0) } ?? 60)
            let y = { (c: Double) in g.size.height * (1 - (c - lo) / (hi - lo)) }
            ZStack {
                Path { p in p.move(to: CGPoint(x: 0, y: y(line))); p.addLine(to: CGPoint(x: g.size.width, y: y(line))) }
                    .stroke(Color.primary.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                Path { p in
                    for (i, s) in samples.enumerated() {
                        let pt = CGPoint(x: g.size.width * s.date.timeIntervalSince(t0) / span, y: y(s.celsius))
                        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                }
                .stroke(Color.orange, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
        .accessibilityLabel("Battery temperature over the last 30 minutes")
    }
}
