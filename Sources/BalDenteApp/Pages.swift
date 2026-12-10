import BalDenteCore
import SwiftUI

/// Everything in the main window's sidebar, grouped the way people look for things.
enum SettingsPage: String, CaseIterable, Identifiable {
    case overview = "Overview", zones = "Zones", charging = "Charging", schedules = "Schedules", history = "Battery History"
    case menuBar = "Menu Bar", settings = "Settings"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .overview: "gauge.with.dots.needle.67percent"
        case .zones: "location.fill"
        case .charging: "bolt.batteryblock.fill"
        case .schedules: "alarm.fill"
        case .history: "chart.xyaxis.line"
        case .menuBar: "macwindow.on.rectangle"
        case .settings: "gearshape.fill"
        }
    }

    var tint: Color {
        switch self {
        case .overview: .green
        case .zones: .orange
        case .charging: .yellow
        case .schedules: .pink
        case .history: .mint
        case .menuBar: .indigo
        case .settings: .gray
        }
    }

    var subtitle: String {
        switch self {
        case .overview: "Where your battery stands and what BalDente is doing about it."
        case .zones: "Charge limits that follow your Wi-Fi and saved places."
        case .charging: "How BalDente holds the limit: heat, sailing, the macOS limit and Low Power Mode."
        case .schedules: "Charge, drain or calibrate at set times: Ready by, your calendar, sleep and repeating tasks."
        case .history: "Battery health and cycle count over time."
        case .menuBar: "The live menu bar icon and the status panel it opens."
        case .settings: "Appearance, startup, the helper, notifications, backups and updates."
        }
    }

    /// The sidebar sections.
    static let groups: [(title: String?, pages: [SettingsPage])] = [
        (nil, [.overview, .zones, .charging, .schedules, .history]),
        ("App", [.menuBar, .settings]),
    ]

    /// Resolves current or legacy `lastPage` defaults (from before pages were merged) into a page and optional sub-tab.
    static func resolveStored(_ rawValue: String) -> (page: SettingsPage, menuBarTab: MenuBarTab?, settingsTab: SettingsTab?) {
        if let exact = SettingsPage(rawValue: rawValue) { return (exact, nil, nil) }
        switch rawValue {
        case "Charging Tools": return (.charging, nil, nil)
        case "Menu Bar Icon": return (.menuBar, .icon, nil)
        case "Battery Display": return (.menuBar, .battery, nil)
        case "Network": return (.menuBar, .network, nil)
        case "Bluetooth": return (.menuBar, .bluetooth, nil)
        case "Audio": return (.menuBar, .audio, nil)
        case "Status Panel": return (.menuBar, .panel, nil)
        case "Appearance": return (.settings, nil, .appearance)
        case "General": return (.settings, nil, .system)
        case "About": return (.settings, nil, .about)
        default: return (.overview, nil, nil)
        }
    }
}

/// Tabs of the Menu Bar page, under its sticky live preview.
enum MenuBarTab: String, CaseIterable, Identifiable {
    case icon = "Icon"
    case battery = "Battery"
    case network = "Network"
    case bluetooth = "Bluetooth"
    case audio = "Audio"
    case panel = "Status Panel"

    var id: String { rawValue }
}

/// Tabs of the Settings page.
enum SettingsTab: String, CaseIterable, Identifiable {
    case appearance = "Appearance"
    case system = "System"
    case alerts = "Alerts & Habits"
    case data = "Data & Reset"
    case about = "About"

    var id: String { rawValue }
}

/// Every setting you can search for. Titles must match the on-screen row or card titles, because a search jump
/// scrolls to and flashes the view whose title (or `anchor`) matches.
enum SettingsIndex {
    private static let catalog: [(item: SettingsItem, menuTab: MenuBarTab?, settingsTab: SettingsTab?)] = {
        func i(
            _ t: String,
            _ d: String = "",
            _ k: [String] = [],
            _ p: SettingsPage,
            menuTab: MenuBarTab? = nil,
            settingsTab: SettingsTab? = nil,
            anchor: String? = nil
        ) -> (SettingsItem, MenuBarTab?, SettingsTab?) {
            (SettingsItem(t, d, keywords: k, page: p.rawValue, anchor: anchor), menuTab, settingsTab)
        }
        return [
            // Overview
            i("Drag the charge ring", "Drag the markers on the Overview ring to set where charging stops and resumes for the active zone.", ["limit", "resume", "buffer", "hysteresis", "drag", "ring"], .overview, anchor: "Charge ring"),
            i("Top Up to 100%", "Charge fully now, for a trip, then go back to your zone's limit.", ["charge fully", "full charge", "travel", "boost"], .overview, anchor: "Top Up"),
            i("Automatic zone", "Let Wi-Fi and location choose the limit instead of pinning one.", ["pin", "override", "manual"], .overview, anchor: "Automatic"),
            i("Travel mode", "Hold 100% for 24 hours, then return to your zone's limit.", ["trip", "flight", "airplane", "full charge"], .overview, anchor: "Travel mode"),
            i("Recent changes", "Every limit change with when and why. Clear it any time.", ["activity", "log", "history", "what changed", "why", "events"], .overview),
            // Zones
            i("Zones", "Add, rename and edit zones with their own charge limits.", ["add zone", "new zone", "home", "school", "work", "travel", "delete zone", "icon"], .zones),
            i("Everywhere else", "Default limits when no zone matches.", ["default limits", "fallback", "stop charging at", "resume at", "sailing"], .zones),
            i("Wi-Fi networks", "Networks that put you in a zone. Open a zone to edit them.", ["ssid", "router", "bssid", "add current network"], .zones, anchor: "Zones"),
            i("Saved place", "Switch zones by location with a map circle: search or click a map, or use your current location. Open a zone to set it.", ["location", "radius", "gps", "geofence", "map", "choose on map", "address", "pin"], .zones, anchor: "Zones"),
            // Charging tools
            i("On battery while plugged in", "Hours a week the charger was cut, so the Mac ran from its battery.", ["charger cut", "drain", "hold", "hours", "pause"], .history),
            i("Time above 80%", "Hours a week each zone keeps the battery above 80%, with a suggestion to lower it.", ["wear", "zone", "hours", "high charge", "suggest"], .history),
            i("Ready by", "Reach a chosen charge before you leave each day.", ["schedule", "departure", "leave", "alarm", "weekday", "wake"], .schedules),
            i("System Battery Limit (macOS)", "Read-only status of macOS's built-in 80–95% limit in Battery Settings.", ["macOS charge limit", "system settings", "battery", "firmware", "charger", "ac", "optimized", "pass-through"], .charging),
            i("Sailing", "Let the battery drift down to the resume level before charging again. Off by default.", ["resume", "hysteresis", "drift", "floor", "charger cut"], .charging),
            i("Keep charging while busy", "Leave the charger on for a point or two past the limit while the Mac is busy.", ["load", "cpu", "busy", "overshoot", "battery"], .charging, anchor: "Keep charging while busy"),
            i("Heat Protection", "Pause charging when the battery gets hot.", ["temperature", "thermal", "hot", "cool", "celsius"], .charging),
            i("Heat limit", "The temperature at which charging pauses.", ["celsius", "degrees", "threshold"], .charging, anchor: "Heat Protection"),
            i("Discharge", "Drain to a level with the charger plugged in.", ["drain", "lower", "run down"], .schedules),
            i("Calibration", "Drain to 15%, charge to 100%, rest an hour.", ["calibrate", "accuracy", "percentage wrong", "cycle"], .schedules),
            i("Calibration schedule", "Repeat calibration on chosen days of the month.", ["repeat", "monthly", "calibrate at"], .schedules, anchor: "Calibration"),
            i("Low Power Mode", "Ask macOS to reduce power use.", ["energy", "save power", "efficiency"], .charging),
            i("Stop charging when sleeping", "Cut the charger as the Mac sleeps so it can't charge past the limit.", ["sleep", "lid", "overnight", "close"], .schedules),
            i("Stay awake until the limit", "Keep the Mac awake only while it charges toward the limit.", ["sleep", "lid closed", "clamshell", "disable sleep"], .schedules),
            i("Calibrate overnight", "Once a month, calibrate when you plug in at night.", ["overnight", "night", "monthly", "automatic calibration"], .schedules),
            i("Automatic Discharge", "Drain to the limit on its own when it drops below the battery.", ["auto discharge", "drain", "lower limit"], .schedules),
            i("Open Battery Settings", "Shown when a zone or task needs a higher macOS charge limit than the one set: says which step to pick and opens System Settings > Battery.", ["macos", "charge limit", "raise", "system settings", "prompt"], .charging),
            i("Travel time", "Say when you must arrive and how long the trip takes; Ready by finishes charging when you leave.", ["commute", "arrive", "drive", "minutes", "leave time", "ready by"], .schedules, anchor: "Ready by"),
            i("Cooling down", "While Heat Protection holds the charger, the last 30 minutes of temperature and when charging should resume.", ["heat", "hot", "temperature", "trend", "paused", "resume"], .overview, anchor: "Cooling down"),
            i("Leaving soon", "Within a day of a Ready by departure: when charging will start, or why it won't.", ["ready by", "preview", "departure", "wrong zone", "not plugged in"], .overview, anchor: "Leaving soon"),
            i("Save energy on battery", "Turn Low Power Mode on automatically whenever the Mac runs on its battery.", ["low power", "energy", "unplugged", "automatic"], .charging, anchor: "Low Power Mode"),
            i("Catch up if the Mac was asleep", "Run a missed scheduled task when the Mac wakes within a day.", ["schedule", "missed", "wake", "task"], .schedules, anchor: "Schedule"),
            i("Charge normally for a while", "From the menu bar panel's clock button, lift the limit for 1, 2, 4 or 24 hours.", ["timer", "temporary", "pause limit", "full charge", "menu bar"], .menuBar, menuTab: .panel, anchor: "Displayed Items"),
            i("Zone suggestions", "Offers to add a Wi-Fi network you join often to a zone. Only suggests; nothing changes until you tap.", ["wifi", "network", "new zone", "habit", "cafe", "suggest"], .settings, settingsTab: .alerts, anchor: "Habit suggestions"),
            i("Copy diagnostics", "Copy a report of your Mac, helper and settings to paste into a bug report.", ["support", "bug", "report", "debug", "issue", "log"], .settings, settingsTab: .data),
            i("Automation links", "baldente:// links and `baldente get` for Shortcuts, Run Shell Script and scripts.", ["shortcuts", "url", "script", "cli", "terminal", "command line", "siri", "pin zone", "path", "run shell script", "open urls"], .settings, settingsTab: .data),
            i("MagSafe LED", "Green at the limit, orange while charging.", ["light", "green", "orange", "led", "indicator"], .charging),
            i("Schedule", "Run Top Up, Discharge, Calibration or Low Power Mode on a schedule.", ["task", "repeat", "daily", "weekly", "monthly", "automation", "catch up", "history"], .schedules),
            i("Power flow", "Watts from the charger and battery to the Mac, on Overview.", ["watts", "sankey", "gauge", "hardware percentage", "power"], .overview),
            i("Calendar Ready by", "Be full a set time before your next calendar event.", ["calendar", "event", "meeting", "schedule", "automatic", "leave"], .schedules),
            i("Battery Health Advisor", "Cycle budget and care tips for your Mac model, from Apple's published figures.", ["health", "lifespan", "cycles", "tips", "storage", "heat", "model", "macbook"], .history),
            i("Export history", "Save the daily battery log as a CSV file.", ["csv", "download", "save", "backup"], .history),
            i("Reset history", "Delete the log and start fresh, for example after a battery replacement.", ["clear", "delete", "new battery", "baseline"], .history),
            i("Battery History", "Browse daily readings, health and cycle counts by day, week, month, year to date or total.", ["range", "scroll", "graph", "chart", "health trend", "cycles", "log", "degradation"], .history),
            // Menu bar icon -> Icon tab
            i("Show BalDente in", "Menu bar, Dock or both.", ["placement", "dock icon", "menu bar icon", "hide"], .menuBar, menuTab: .icon),
            i("Icon size", "Menu bar render size, 16 to 36 pt.", ["bigger", "smaller", "scale"], .menuBar, menuTab: .icon),
            i("Ring stroke width", "Line thickness of the ring.", ["thickness", "bold", "light", "thin"], .menuBar, menuTab: .icon),
            i("Dock icon background", "Light, dark or follow the system.", ["dock tile", "appearance"], .menuBar, menuTab: .icon),
            i("State combinations", "A gallery of common icon states.", ["gallery", "samples", "examples"], .menuBar, menuTab: .icon),
            i("Can't find the menu bar icon?", "The notch can hide icons in a crowded menu bar.", ["notch", "hidden", "missing", "crowded"], .menuBar, menuTab: .icon),
            // Menu bar icon -> Battery tab
            i("Show battery percentage", "The number in the ring's top gap.", ["number", "digits", "battery display"], .menuBar, menuTab: .battery),
            i("Show a bolt while charging", "A bolt replaces the number while charging.", ["bolt", "plug", "lightning"], .menuBar, menuTab: .battery),
            i("Menu bar charging effect", "Animate the charging highlight in the menu bar.", ["animation", "animate", "comet", "glow", "moving", "reduce motion"], .menuBar, menuTab: .battery),
            i("Dock charging effect", "Animate the charging highlight in the Dock icon.", ["animation", "animate"], .menuBar, menuTab: .battery),
            i("Charging bolt pulse", "The bolt swells and glows as the comet passes.", ["animation", "bolt"], .menuBar, menuTab: .battery),
            i("Test charging animation", "Plays the animation without a charger.", ["preview", "demo", "try"], .menuBar, menuTab: .battery),
            i("Wave speed", "How fast the charging animation runs. Lower is slower.", ["animation", "speed", "faster", "slower", "wave"], .menuBar, menuTab: .battery),
            i("Show percentage next to the icon while charging", "Battery level as text beside the icon while charging or plugged in.", ["percent", "percentage", "text", "charging"], .menuBar, menuTab: .battery),
            i("Show time remaining", "Minutes to full or empty beside the icon.", ["time", "minutes", "hours", "text", "estimate"], .menuBar, menuTab: .battery),
            i("Percentage/bolt size", "The number and bolt share this size.", ["font", "scale"], .menuBar, menuTab: .battery),
            i("Show battery percentage in the connection position", "Number in the middle instead of Wi-Fi.", ["middle", "center"], .menuBar, menuTab: .battery),
            i("Color the arc by battery state", "Red when low, yellow in Low Power Mode, green on power.", ["colour", "green", "red", "yellow", "status colors"], .menuBar, menuTab: .battery),
            i("Low battery threshold", "Below this level the ring turns red.", ["low", "red", "warning"], .menuBar, menuTab: .battery),
            i("Full ring level", "Which level counts as a full ring.", ["limit", "80%", "100%", "follow limit"], .menuBar, menuTab: .battery),
            // Menu bar icon -> Network tab
            i("Middle slot", "What the middle of the icon shows.", ["input source", "keyboard", "language", "network"], .menuBar, menuTab: .network),
            i("Show network problems instead", "Offline states beat the input source.", ["offline", "error"], .menuBar, menuTab: .network),
            i("Wi-Fi icon size", "Scale the network icon inside the ring.", ["bigger", "scale"], .menuBar, menuTab: .network),
            i("Use Wi-Fi icon for Ethernet", "Show Wi-Fi bars for a wired connection.", ["cable", "wired", "lan"], .menuBar, menuTab: .network),
            i("Use Wi-Fi icon for Personal Hotspot", "Show Wi-Fi bars on a phone hotspot.", ["tethering", "iphone", "cellular"], .menuBar, menuTab: .network),
            i("Show local IP address", "Your private LAN address in the panel.", ["ip", "address", "lan", "privacy"], .menuBar, menuTab: .network),
            // Menu bar icon -> Bluetooth tab
            i("Replace the network icon with a Bluetooth device icon", "Headphones show in the middle while audio plays.", ["airpods", "headphones", "earbuds", "bluetooth"], .menuBar, menuTab: .bluetooth),
            i("Let network errors take priority", "Offline beats the Bluetooth icon.", ["offline", "error"], .menuBar, menuTab: .bluetooth),
            i("Bluetooth audio icon", "Pick earbuds, headphones, headset or speaker.", ["airpods", "glyph", "symbol"], .menuBar, menuTab: .bluetooth),
            i("Bluetooth icon size", "Scale the Bluetooth icon.", ["bigger", "scale"], .menuBar, menuTab: .bluetooth),
            i("Use blue for Bluetooth volume", "Volume dots turn blue on Bluetooth audio.", ["color", "colour"], .menuBar, menuTab: .bluetooth),
            i("Show Bluetooth battery levels", "Battery of connected devices in the panel.", ["airpods", "case", "left", "right"], .menuBar, menuTab: .bluetooth),
            i("Show Bluetooth power control", "A Bluetooth on/off switch in the panel.", ["toggle", "radio"], .menuBar, menuTab: .bluetooth),
            i("Maximum visible Bluetooth devices", "How many show before Show all.", ["list", "count"], .menuBar, menuTab: .bluetooth),
            // Menu bar icon -> Audio tab
            i("Display style", "Volume as four dots or a continuous arc.", ["volume", "dots", "arc", "indicator", "audio"], .menuBar, menuTab: .audio),
            i("Maximum visible output devices", "How many show before Show all.", ["speakers", "list", "count"], .menuBar, menuTab: .audio),
            i("Adjust volume by scrolling", "Scroll over the panel's volume slider.", ["scroll wheel", "trackpad"], .menuBar, menuTab: .audio),
            i("Natural scrolling", "Scrolling up always raises volume.", ["direction", "inverted"], .menuBar, menuTab: .audio),
            // Status panel
            i("Displayed Items", "Choose and reorder the panel's sections.", ["sections", "order", "drag", "microphone", "input source", "vpn", "hide"], .menuBar, menuTab: .panel),
            i("Show status panel", "Open the panel for nearby Wi-Fi networks, devices and charging controls.", ["wifi", "scan", "wireless", "available networks", "refresh"], .menuBar, menuTab: .panel),
            i("Global shortcut", "Open the status panel from any app.", ["hotkey", "keyboard", "key combination"], .menuBar, menuTab: .panel),
            // Appearance
            i("Background", "Follow the active zone, pick a preset or choose your own colors.", ["theme", "colors", "aurora", "preset", "custom", "gradient"], .settings, settingsTab: .appearance),
            i("Animate the background", "Drifting background animation.", ["motion", "energy", "performance"], .settings, settingsTab: .appearance),
            i("Compact mode", "A dense, standard Mac layout in a small window.", ["layout", "small window", "dense", "regular mode"], .settings, settingsTab: .appearance),
            // General -> System tab
            i("Launch at login", "Start BalDente when you log in.", ["startup", "boot", "login items", "autostart"], .settings, settingsTab: .system),
            i("Status refresh interval", "How often signal strength is checked.", ["poll", "energy", "battery drain", "seconds"], .settings, settingsTab: .system),
            i("Background helper", "The root helper that switches charging. Install, update or remove it.", ["daemon", "install", "uninstall", "update", "reinstall", "permission", "password"], .settings, settingsTab: .system),
            i("Location access", "Needed to read Wi-Fi names and use saved places.", ["permission", "privacy", "wifi name", "ssid"], .settings, settingsTab: .system),
            // General -> Alerts & Habits tab
            i("Smart notifications", "Battery health drops.", ["alerts", "health", "warning"], .settings, settingsTab: .alerts),
            i("Change notifications", "Notify on zone switches, Ready by, heat, habits, Top Up and helper problems. Mute any kind.", ["alerts", "mute", "silence", "zone switch", "notify", "banner"], .settings, settingsTab: .alerts),
            i("Suggest a charge plan from my routine", "Learn when you usually unplug and suggest a Ready by plan.", ["habit", "routine", "learn", "suggestion", "unplug", "privacy"], .settings, settingsTab: .alerts),
            i("Clear learned habits", "Delete the recorded unplug times and often-used Wi-Fi names.", ["habit", "privacy", "delete", "reset", "routine", "wifi"], .settings, settingsTab: .alerts),
            // General -> Data & Reset tab
            i("Show tutorial again", "Replay the short tour.", ["tour", "help", "intro", "onboarding", "guide", "welcome", "defaults"], .settings, settingsTab: .data),
            i("Export settings", "Back up zones and limits to a file, or import them on another Mac.", ["backup", "restore", "import", "json", "transfer"], .settings, settingsTab: .data),
            i("Reset icon and panel settings", "Charging limits and zones are not affected.", ["defaults", "restore"], .settings, settingsTab: .data),
            // About
            i("Check for updates automatically", "Look for a new release about once a day.", ["update", "upgrade", "new version", "release", "automatic"], .settings, settingsTab: .about),
            i("Check for updates now", "See whether a newer version is out.", ["update", "upgrade", "new version", "download", "release"], .settings, settingsTab: .about),
            i("Support BalDente", "Donate on Ko-fi or Buy Me a Coffee. BalDente stays free.", ["donate", "coffee", "ko-fi", "tip", "sponsor", "support", "money"], .settings, settingsTab: .about),
            i("Settings backups", "Copies of your settings from before each update. Restore one if something looks wrong.", ["restore", "backup", "undo", "revert", "update"], .settings, settingsTab: .about),
            i("What's New", "The changes in every version, newest first.", ["changelog", "release notes", "history", "updates", "versions", "changes"], .settings, settingsTab: .about),
            i("About BalDente", "Version, credits and licenses.", ["version", "credits", "license", "status trio"], .settings, settingsTab: .about),
        ]
    }()

    static let search = SettingsSearch(all)

    static let all: [SettingsItem] = {
        #if DEBUG
        for p in problems() { assertionFailure("SettingsIndex: \(p)") }
        #endif
        return catalog.map(\.item)
    }()

    /// Entries a search jump couldn't open correctly: a Menu Bar or Settings entry without its tab, a tab on a page that has none,
    /// or two entries with the same id. Checked in debug builds.
    static func problems() -> [String] {
        var out: [String] = [], seen = Set<String>()
        for e in catalog {
            let page = SettingsPage(rawValue: e.item.page)
            if page == .menuBar, e.menuTab == nil { out.append("\(e.item.title) needs a menuTab") }
            if page == .settings, e.settingsTab == nil { out.append("\(e.item.title) needs a settingsTab") }
            if page != .menuBar, e.menuTab != nil { out.append("\(e.item.title) has a menuTab off the Menu Bar page") }
            if page != .settings, e.settingsTab != nil { out.append("\(e.item.title) has a settingsTab off the Settings page") }
            if !seen.insert(e.item.id).inserted { out.append("duplicate \(e.item.id)") }
        }
        return out
    }

    static func page(for item: SettingsItem) -> SettingsPage { SettingsPage(rawValue: item.page) ?? .overview }
    static func menuBarTab(for item: SettingsItem) -> MenuBarTab? { catalog.first { $0.item.id == item.id }?.menuTab }
    static func settingsTab(for item: SettingsItem) -> SettingsTab? { catalog.first { $0.item.id == item.id }?.settingsTab }
    /// The tabs that hold the setting with this anchor (or title), so a jump by anchor alone (the tour, Overview cards) opens the right tab.
    static func tabs(forAnchor a: String) -> (menuBar: MenuBarTab?, settings: SettingsTab?) {
        guard let e = catalog.first(where: { $0.item.anchor == a || $0.item.title == a }) else { return (nil, nil) }
        return (e.menuTab, e.settingsTab)
    }
}

// MARK: Flashing a setting after a search jump

private struct FocusedSettingKey: EnvironmentKey { static let defaultValue: String? = nil }

extension EnvironmentValues {
    /// The anchor of the setting a search just jumped to, so it can flash.
    var focusedSetting: String? {
        get { self[FocusedSettingKey.self] }
        set { self[FocusedSettingKey.self] = newValue }
    }
}

private struct SettingAnchor: ViewModifier {
    let id: String
    @Environment(\.focusedSetting) private var focused

    func body(content: Content) -> some View {
        content
            .id(id)
            .tourAnchor(id)
            // An outline and glow drawn on top, so it still shows over glass cards (a background would be hidden by them).
            .overlay {
                RoundedRectangle(cornerRadius: 22)
                    .fill(Color.accentColor.opacity(0.10))
                    .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.accentColor, lineWidth: 3))
                    .shadow(color: Color.accentColor.opacity(0.55), radius: 12)
                    .padding(-5).opacity(focused == id ? 1 : 0).allowsHitTesting(false)
            }
            .animation(.easeInOut(duration: 0.35), value: focused)
    }
}

extension View {
    /// Marks a row or card as something search can jump to.
    func settingAnchor(_ id: String) -> some View { modifier(SettingAnchor(id: id)) }
}
