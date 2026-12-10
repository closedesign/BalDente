import BalDenteCore
import SwiftUI

// The pages that used to be sheets, a footer, or a separate Settings window.

// MARK: Zones

struct ZonesPage: View {
    @ObservedObject var model: Model
    @State private var sheet: ActiveSheet?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Label(model.networks.first ?? "No network detected", systemImage: "wifi")
                    .font(.callout).padding(.horizontal, 12).padding(.vertical, 7).liquidPanel(cornerRadius: 99)
                Text(model.config.overrideZone.map { "Pinned to \($0)" } ?? "Automatic")
                    .font(.callout).foregroundStyle(.secondary)
                Spacer()
                if model.config.overrideZone != nil {
                    Button { model.config.overrideZone = nil } label: { pill("Back to Automatic", "wand.and.stars") }.buttonStyle(.liquid)
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 210, maximum: 230), spacing: 20)], alignment: .leading, spacing: 20) {
                ForEach(model.config.zones) { z in
                    ZoneTile(zone: z.showing(sailing: model.sailing), active: model.target.zoneID == z.id,
                             pinned: model.config.overrideZone == z.name,
                             onSelect: { model.config.overrideZone = model.config.overrideZone == z.name ? nil : z.name },
                             onEdit: { sheet = .zone(z.id) })
                }
                AddTile { sheet = .zone(model.addZone().id) }
                DefaultTile(upper: model.config.defaultUpper,
                            lower: ResumeLevel.effective(upper: model.config.defaultUpper, lower: model.config.defaultLower, sailing: model.sailing),
                            active: model.target.zoneID == nil && model.target.label == "Default") { sheet = .defaults }
                    .settingAnchor("Everywhere else")
            }
            .padding(.vertical, 20)
            .settingAnchor("Zones")
            Text("Tap a zone to pin it, or the sliders button to edit its limits, Wi-Fi networks and saved place. A zone whose Wi-Fi matches wins over one whose map circle you're inside; everywhere else uses the default limits.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .sheets(model, $sheet)
    }
}

// MARK: Appearance

struct AppearancePage: View {
    @ObservedObject var model: Model

    var body: some View {
        MasonryLayout() {
            SettingsGroup("Background") { BackgroundControls(model: model) }
            SettingsGroup("Window") {
                SettingRow("sparkles", .purple, "Animate the background",
                           "Pauses by itself when the app is in the background. Turn it off to save a little more energy.") {
                    Toggle("", isOn: Binding(get: { model.appearance.animated }, set: { model.appearance.animated = $0 }))
                        .labelsHidden().toggleStyle(LiquidSwitchStyle(tint: .purple))
                }
                SettingRow("rectangle.compress.vertical", .indigo, "Compact mode",
                           "A dense, standard Mac layout in a smaller window. Every page stays one click away in regular mode.") {
                    Toggle("", isOn: Binding(get: { model.appearance.compact }, set: { model.appearance.compact = $0 }))
                        .labelsHidden().toggleStyle(LiquidSwitchStyle(tint: .indigo))
                }
            }
        }
    }
}

// MARK: General

/// The Settings page: one row of tabs over Appearance, the old General page's three tabs, and About.
struct SettingsPageView: View {
    @ObservedObject var model: Model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tabTint: Color {
        switch model.settingsTab {
        case .appearance: .purple
        case .system: .blue
        case .alerts: .orange
        case .data: .green
        case .about: .gray
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            LiquidSegmentedPicker(
                options: SettingsTab.allCases.map { ($0, $0.rawValue) },
                selection: $model.settingsTab,
                tint: tabTint,
                label: "Settings section"
            )
            .frame(maxWidth: 620)

            Group {
                switch model.settingsTab {
                case .appearance: AppearancePage(model: model)
                case .about: VStack(alignment: .leading, spacing: 22) { AboutPage(model: model) }
                default: GeneralPage(model: model)
                }
            }
            .id(model.settingsTab)
            .transition(.opacity.combined(with: .offset(y: 6)))
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.18), value: model.settingsTab)
    }
}

/// System, Alerts & Habits and Data & Reset tabs of Settings.
struct GeneralPage: View {
    @ObservedObject var model: Model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var helperState: (text: String, color: Color) {
        if model.status != nil { return model.helperOutdated ? ("Update available", .orange) : ("Running", .green) }
        return model.helperInstalled ? ("Not responding", .red) : ("Not installed", .secondary)
    }

    var body: some View {
        MasonryLayout { tabContent }
    }

    @ViewBuilder private var tabContent: some View {
        switch model.settingsTab {
        case .appearance, .about: EmptyView()   // drawn by AppearancePage / AboutPage
        case .system:
            SettingsGroup("Startup") {
                SettingRow("power", .green, "Launch at login", "Start BalDente automatically when you log in.") {
                    Toggle("", isOn: Binding(get: { model.launchAtLogin }, set: { model.launchAtLogin = $0 })).labelsHidden().toggleStyle(LiquidSwitchStyle(tint: .green))
                }
                SettingRow("timer", .blue, "Status refresh interval",
                           "How often signal strength and other unannounced changes are checked. Faster uses more energy.") {
                    ValueSlider(value: Binding(get: { Double(model.trio.refreshSeconds) }, set: { model.trio.refreshSeconds = Int($0) }),
                                range: 2...30, step: 1) { "\(Int($0)) s" }
                }
            }
            SettingsGroup("Charging helper") {
                SettingRow("lock.shield.fill", .orange, "Background helper",
                           "A small root helper switches the charger. It starts at every boot and asks for your password once to install.") {
                    GlassEffectContainer(spacing: 8) {
                        HStack(spacing: 8) {
                            Text(helperState.text).font(.callout.weight(.semibold)).foregroundStyle(helperState.color)
                            Button(model.status != nil ? (model.helperOutdated ? "Update" : "Reinstall") : "Install") { model.setUp() }
                                .buttonStyle(.liquid).disabled(model.busy)
                            if model.helperInstalled { Button("Remove") { model.removeHelper() }.buttonStyle(.liquid).disabled(model.busy) }
                        }
                    }
                }
                if let e = model.setupError { Text(e).font(.caption).foregroundStyle(.red).padding(.leading, 48) }
                Text("Details and errors are logged to /var/log/baldente.log.").font(.caption).foregroundStyle(.secondary).padding(.leading, 48)
            }
            SettingsGroup("Permissions") {
                SettingRow("location.fill", .blue, "Location access",
                           model.locationAllowed
                           ? "Allowed. BalDente can read Wi-Fi names and watch your saved places. Current network: \(model.networks.first ?? "none")."
                           : "macOS hides Wi-Fi names and blocks saved places without Location access. The router address is used meanwhile.") {
                    if model.locationAllowed { Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.callout) }
                    else { Button("Allow…") { model.requestLocation() }.buttonStyle(.liquid) }
                }
            }
        case .alerts:
            SettingsGroup("Notifications") {
                SettingRow("bell.badge.fill", .red, "Smart notifications",
                           "Tells you if battery health drops 2 points in a month. Checked with the once-a-day log.") {
                    Toggle("", isOn: Binding(get: { model.trio.smartNotifications }, set: { model.trio.smartNotifications = $0 })).labelsHidden().toggleStyle(LiquidSwitchStyle(tint: .red))
                }
                SettingRow("bell.and.waves.left.and.right.fill", .orange, "Change notifications",
                           "A notification every time the charge limit changes, with the reason. Everything is also listed under Recent changes on Overview, even when muted.") {
                    EmptyView()
                }
                ForEach(NotifyCategory.allCases) { c in
                    Toggle(c.title, isOn: Binding(get: { !model.muted.contains(c) },
                                                  set: { if $0 { model.muted.remove(c) } else { model.muted.insert(c) } }))
                        .toggleStyle(LiquidSwitchStyle(tint: .orange)).padding(.leading, 48)
                }
            }
            SettingsGroup("Habit suggestions") {
                SettingRow("sparkles", .orange, "Suggest a charge plan from my routine",
                           "Learns when you usually unplug and offers a Ready by plan, and notices Wi-Fi networks you use often that no zone has. It only suggests: nothing changes until you accept.") {
                    Toggle("", isOn: $model.habitsEnabled).labelsHidden().toggleStyle(LiquidSwitchStyle(tint: .orange))
                }
                SettingRow("trash", .gray, "Clear learned habits",
                           "What's recorded: the time and weekday when you unplug the charger or leave a zone on battery, for the last 8 weeks (\(model.habitSampleCount) days so far), and the names of Wi-Fi networks you join that no zone has, for the last 4 weeks. It stays on this Mac (habits.json, network-habits.json) and is never sent anywhere.") {
                    Button("Clear") { model.clearHabits() }.buttonStyle(.liquid)
                }
            }
        case .data:
            SettingsGroup("Settings file and support") {
                SettingRow("square.and.arrow.up", .blue, "Export settings",
                           "Save your zones, limits and appearance to a file. It includes Wi-Fi names and saved places, so keep it private.") {
                    Button("Export…") { model.exportSettings() }.buttonStyle(.liquid)
                }
                SettingRow("square.and.arrow.down", .green, "Import settings",
                           "Load a settings file from another Mac. Your current settings are backed up first.") {
                    Button("Import…") { model.importSettings() }.buttonStyle(.liquid)
                }
                SettingRow("stethoscope", .pink, "Copy diagnostics",
                           "Copies versions, helper state and recent changes for a bug report. No Wi-Fi names or places are included.") {
                    Button("Copy") { model.copyDiagnostics() }.buttonStyle(.liquid)
                }
                SettingRow("terminal", .indigo, "Automation links",
                           "Shortcuts' Open URLs action or a script can run baldente://topup, travel/on, discharge/60, calibrate, lowpower/on, automatic, zone/Home (pin a zone) and cancel. In Run Shell Script, baldente get state|percent|limit|temperature|zone prints a value; Copy command path gives its full path.") {
                    Button("Copy list") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString("baldente://topup\nbaldente://topup/off\nbaldente://travel/on\nbaldente://travel/off\nbaldente://discharge/60\nbaldente://calibrate\nbaldente://lowpower/on\nbaldente://lowpower/off\nbaldente://automatic\nbaldente://zone/Home\nbaldente://cancel", forType: .string)
                    }.buttonStyle(.liquid)
                    Button("Copy command path") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/baldente").path, forType: .string)
                    }.buttonStyle(.liquid)
                }
                if !model.settingsFileMessage.isEmpty {
                    Text(model.settingsFileMessage).font(.caption).foregroundStyle(.secondary).padding(.leading, 48)
                }
            }
            SettingsGroup("Help") {
                SettingRow("graduationcap.fill", .blue, "Show tutorial again", "The short tour of limits, zones, Ready by, heat protection and the menu bar icon.") {
                    Button("Show") { model.showTutorial = true }.buttonStyle(.liquid)
                }
            }
            SettingsGroup("Reset") {
                SettingRow("arrow.counterclockwise", .gray, "Reset icon and panel settings", "Charging limits and zones are not affected.") {
                    Button("Reset") { model.trio = TrioPrefs() }.buttonStyle(.liquid)
                }
            }
        }
    }
}

// MARK: About

/// Where people can chip in. BalDente is free; these are optional.
enum SupportLinks {
    static let kofi = URL(string: "https://ko-fi.com/closedesign")!
    static let coffee = URL(string: "https://www.buymeacoffee.com/closedesign")!
}

/// The two donate buttons, reused on About, Overview and the compact layout.
struct DonateButtons: View {
    var body: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Link(destination: SupportLinks.kofi) { pill("Ko-fi", "heart.fill") }
                    .buttonStyle(.liquidProminent).tint(.pink)
                Link(destination: SupportLinks.coffee) { pill("Buy Me a Coffee", "cup.and.saucer.fill") }
                    .buttonStyle(.liquidProminent).tint(.orange)
            }
        }
    }
}

struct AboutPage: View {
    @ObservedObject var model: Model

    var body: some View {
        SettingsGroup("Support BalDente") {
            Text("BalDente is free and will stay free, with no paid tier. If it saved your battery, a coffee helps keep it updated and working on more Macs.")
                .fixedSize(horizontal: false, vertical: true)
            DonateButtons().padding(.top, 4)
        }
        UpdatesSection(model: model)
        SettingsGroup("What's New") {
            let entries = WhatsNew.allEntries(in: (Bundle.main.url(forResource: "CHANGELOG", withExtension: "md")
                .flatMap { try? String(contentsOf: $0, encoding: .utf8) }) ?? "")
            if entries.isEmpty {
                Text("The change history isn't available in this build. See the Releases page on GitHub.")
                    .foregroundStyle(.secondary)
            }
            ForEach(entries) { e in
                LiquidAccordion(title: e.heading) {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(e.items, id: \.self) { item in
                            // LocalizedStringKey renders the changelog's **bold** and `code`; the hanging bullet keeps wrapped lines aligned.
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("•").foregroundStyle(.secondary)
                                Text(LocalizedStringKey(item)).fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        SettingsGroup("About BalDente") {
            Text("BalDente \(appVersionText)").font(.headline)
            Text("A free battery charge limiter for macOS with zones, Ready by, heat protection and calibration, plus a combined menu bar icon for battery, network and volume.")
                .fixedSize(horizontal: false, vertical: true)
            Button { model.showTutorial = true } label: { pill("Show tutorial again", "graduationcap.fill") }.buttonStyle(.liquid)
            Text("The combined icon's design, settings and charging animation follow Status Trio by lingyired (Apache-2.0), github.com/lingyired/status-trio. BalDente draws it with its own code.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}
