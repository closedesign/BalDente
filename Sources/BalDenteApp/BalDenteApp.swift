import BalDenteCore
import SwiftUI

/// BalDente lives in the menu bar: closing the settings window must not quit the app (and take the icon with it).
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main
struct BalDenteApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = Model()

    var body: some Scene {
        Window("BalDente", id: "main") {
            RootView(model: model)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 780)
        .commands { ChargingCommands(model: model) }

        // The menu bar icon itself is an AppKit status item (see StatusItemController), so it can animate frame by frame.
    }
}

struct ChargingCommands: Commands {
    @ObservedObject var model: Model

    var body: some Commands {
        CommandGroup(replacing: .newItem) {}
        // Replaces macOS's "Help isn't available" with the tour.
        CommandGroup(replacing: .help) {
            Button("BalDente Tutorial") { model.showTutorial = true; WindowOpener.open("main") }
        }
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") { model.appearance.compact = false; model.go(.settings); WindowOpener.open("main") }.keyboardShortcut(",")
        }
        CommandGroup(after: .toolbar) {
            Button(model.appearance.compact ? "Switch to Regular Mode" : "Switch to Compact Mode") {
                model.appearance.compact.toggle()
            }.keyboardShortcut("c", modifiers: [.command, .shift])
            Button("Show Status Panel") { model.statusController?.showPanel() }
            Button("Find Setting…") {
                model.searchRequested = true
                if model.appearance.compact { model.appearance.compact = false }
                WindowOpener.open("main")
            }
                .keyboardShortcut("f", modifiers: [.command, .shift])
        }
        CommandMenu("Charging") {
            Button(model.topUpMenuTitle) { model.toggleTopUp() }
                .keyboardShortcut("t")
            Button("Start Calibration") { model.cmd("calibrate") }.keyboardShortcut("k").disabled(model.task != nil)
            Button("Cancel Running Task") { model.cmd("cancel") }.keyboardShortcut(".")
            Divider()
            Button("Automatic Zone") { model.config.overrideZone = nil }.keyboardShortcut("0")
            // Only single digits make a key equivalent; Character("10") would crash.
            ForEach(Array(model.config.zones.enumerated()), id: \.element.id) { i, z in
                if i < 9 {
                    Button("Pin \(z.name)") { model.config.overrideZone = z.name }
                        .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
                } else {
                    Button("Pin \(z.name)") { model.config.overrideZone = z.name }
                }
            }
            Divider()
            Button("Install or Repair Helper…") { model.setUp() }
        }
    }
}
