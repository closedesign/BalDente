import AppKit
import BalDenteCore
import Carbon
import Combine
import SwiftUI

/// Remembers SwiftUI's window opener so AppKit code (the status item, its menu, the hotkey) can open scenes.
@MainActor
enum WindowOpener {
    static var action: OpenWindowAction?

    static func open(_ id: String) {
        NSApp.setActivationPolicy(.regular)   // windows need a Dock icon and the app menu while they're up
        if let a = action { a(id: id) }
        else { NSApp.windows.first { $0.identifier?.rawValue.hasPrefix(id) == true }?.makeKeyAndOrderFront(nil) }
        NSApp.activate(ignoringOtherApps: true)
    }
}

// Carbon hotkey events call a plain C function, so the hook lives in a global.
nonisolated(unsafe) private var hotKeyPressed: (() -> Void)?

/// Owns the menu bar icon, the status panel popover and the live Dock tile.
@MainActor
final class StatusItemController: NSObject {
    private let model: Model
    private let system: SystemMonitor
    private var item: NSStatusItem?
    private let popover = NSPopover()
    private var openPanelWhenWindowIsReady = false
    private var timer: Timer?
    private var animationStart = Date()
    private var bag: Set<AnyCancellable> = []
    private var renderQueued = false
    private var dockView: NSImageView?
    private var hotKey: EventHotKeyRef?
    private var registeredKey: HotKey?
    private var lastDockFrame = Date.distantPast

    init(model: Model) {
        self.model = model
        self.system = model.system
        super.init()
        popover.behavior = .transient
        popover.animates = true
        let host = NSHostingController(rootView: StatusPanel(model: model, system: system))
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        popover.delegate = self

        model.objectWillChange.sink { [weak self] in self?.queueRender() }.store(in: &bag)
        system.objectWillChange.sink { [weak self] in self?.queueRender() }.store(in: &bag)
        NotificationCenter.default.addObserver(self, selector: #selector(windowClosed(_:)), name: NSWindow.willCloseNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(windowBecameKey(_:)), name: NSWindow.didBecomeKeyNotification, object: nil)
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(themeChanged),
                                                            name: NSNotification.Name("AppleInterfaceThemeChangedNotification"), object: nil)

        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in hotKeyPressed?(); return noErr }, 1, &spec, nil, nil)
        hotKeyPressed = { [weak self] in DispatchQueue.main.async { self?.togglePanel() } }
        apply()
        // Nothing publishes between launch and the first poll, so draw now; otherwise the icon stays blank
        // (and a charge already in progress doesn't animate) until something changes.
        queueRender()
    }

    // MARK: Placement, hotkey and refresh rate follow the preferences

    private var lastPrefs: TrioPrefs?

    private func apply() {
        let p = model.trio
        defer { lastPrefs = p }
        if lastPrefs?.placement != p.placement || lastPrefs == nil {
            let wantsItem = p.placement != .dock, wantsDock = p.placement != .menuBar
            if wantsItem, item == nil { makeItem() }
            if !wantsItem, let i = item { NSStatusBar.system.removeStatusItem(i); item = nil; popover.close() }
            if wantsDock {
                NSApp.setActivationPolicy(.regular)
                let v = NSImageView(); dockView = v; NSApp.dockTile.contentView = v
            } else {
                dockView = nil; NSApp.dockTile.contentView = nil; NSApp.dockTile.display()
                if !hasOpenWindow { NSApp.setActivationPolicy(.accessory) }
            }
        }
        if lastPrefs?.refreshSeconds != p.refreshSeconds { system.setPollInterval(p.refreshSeconds) }
        if registeredKey != p.hotKey { registerHotKey(p.hotKey) }
    }

    private func makeItem() {
        let i = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        i.autosaveName = "BalDenteTrio"
        i.button?.target = self
        i.button?.action = #selector(clicked(_:))
        i.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        i.button?.imagePosition = .imageOnly
        item = i
    }

    private func registerHotKey(_ k: HotKey?) {
        if let h = hotKey { UnregisterEventHotKey(h); hotKey = nil }
        registeredKey = k
        guard let k else { return }
        RegisterEventHotKey(k.keyCode, k.modifiers, EventHotKeyID(signature: OSType(0x42444E54), id: 1),
                            GetApplicationEventTarget(), 0, &hotKey)
    }

    private var hasOpenWindow: Bool {
        NSApp.windows.contains { $0.isVisible && $0.styleMask.contains(.titled) && !($0 is NSPanel) }
    }

    /// Without a Dock placement, the Dock icon only shows while a window is open (like Status Trio's settings).
    @objc private func windowClosed(_ n: Notification) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self, self.model.trio.placement == .menuBar, !self.hasOpenWindow else { return }
            NSApp.setActivationPolicy(.accessory)
        }
    }

    /// Any real window (the dashboard at launch, Settings) brings back the Dock icon and the app menu.
    @objc private func windowBecameKey(_ n: Notification) {
        guard let w = n.object as? NSWindow, w.styleMask.contains(.titled), !(w is NSPanel) else { return }
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        if openPanelWhenWindowIsReady {
            openPanelWhenWindowIsReady = false
            DispatchQueue.main.async { [weak self] in self?.showPanel() }
        }
    }

    @objc private func themeChanged() { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.lastStill = nil; self?.render() } }

    // MARK: Rendering

    var state: TrioState {
        var s = TrioState(power: system.effectivePower, net: system.net, audio: system.audio,
                          inputShort: system.inputSources.first { $0.selected }?.short)
        s.fullLevel = model.ringFullLevel
        return s
    }

    private func queueRender() {
        guard !renderQueued else { return }
        renderQueued = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.renderQueued = false
            self.apply()
            self.render()
            self.updateAnimation()
        }
    }

    private var waveClock = WaveClock()

    private var chargingAnimates: Bool {
        let p = system.effectivePower
        return p.charging && !p.charged && !system.reduceMotion && !system.displayAsleep
    }
    private var menuAnimates: Bool { item != nil && model.trio.menuBarChargingEffect && chargingAnimates }
    private var dockAnimates: Bool { dockView != nil && model.trio.dockChargingEffect && chargingAnimates }

    /// 8 to 16 frames a second (about 11 at 1x): a slow animation doesn't need 20, and every frame costs a redraw of the icon.
    private var animationInterval: TimeInterval { 1 / min(16, max(8, 6 + 5 * WaveClock.rate(forSetting: model.trio.chargeWaveSpeed))) }

    private func updateAnimation() {
        let want = menuAnimates || dockAnimates
        if want, let t = timer, abs(t.timeInterval - animationInterval) > 0.002 { t.invalidate(); timer = nil }
        if want, timer == nil {
            animationStart = Date()
            let t = Timer(timeInterval: animationInterval, repeats: true) { _ in
                MainActor.assumeIsolated { [weak self] in self?.render() }
            }
            t.tolerance = 0.01
            RunLoop.main.add(t, forMode: .common)   // keep animating while menus track the mouse
            timer = t
        } else if !want, let t = timer {
            t.invalidate(); timer = nil
            render()
        }
    }

    /// Steady 1.8 s cycles, with one short burst right after plugging in or gaining a percent.
    func currentFrame(gap: CGFloat, boltInGap: Bool, progress: Double) -> ChargingFrame? {
        let now = Date()
        // One clock drives the comet, heartbeat and wave, so the speed setting slows or speeds up the whole effect.
        let speed = WaveClock.rate(forSetting: model.trio.chargeWaveSpeed)
        let wave = waveClock.advance(now: now, speed: speed, cycle: ChargingFrame.steadyCycle)
        var t = waveClock.elapsed, cycle = ChargingFrame.steadyCycle
        if let e = system.chargeEvent, e.date > animationStart.addingTimeInterval(-1) {
            let burst = (e.plugIn ? ChargingFrame.plugInBurst : ChargingFrame.levelUpBurst) / speed
            let dt = now.timeIntervalSince(e.date)
            if dt < burst { t = dt * speed; cycle = burst * speed } else { t = (dt - burst) * speed }
        }
        guard var f = ChargingFrame.at(progress: progress, t: t, cycle: cycle, gap: gap, boltInGap: boltInGap) else { return nil }
        // The wave runs on its own clock so its speed is independent of the comet and the plug-in burst.
        f.wavePhase = wave
        return f
    }

    private func frame(for s: TrioState) -> ChargingFrame? {
        let p = model.trio
        let top = TrioRules.topIndicator(charging: s.power.charging, plugged: s.power.plugged, showPercentage: p.showPercentage,
                                         showChargingIndicator: p.showChargingIndicator, percentageWhenConnected: p.percentageWhenConnected)
        let gap: CGFloat = top == .bolt ? TrioGeometry.boltGap * p.symbolScale : top == .number ? TrioGeometry.numberGap * p.symbolScale : 0
        return currentFrame(gap: gap, boltInGap: top == .bolt, progress: TrioRules.ringProgress(percent: s.power.percent, full: s.fullLevel))
    }

    /// What the last still (non-animated) render showed. Any model change calls render(), most of them irrelevant to the icon.
    private var lastStill: (state: TrioState, prefs: TrioPrefs, text: String)?
    private var lastLabel = ""

    private func render() {
        let s = state, p = model.trio
        let text = menuText(s)
        if timer == nil {
            if let l = lastStill, l.state == s, l.prefs == p, l.text == text { return }
            lastStill = (s, p, text)
        } else {
            lastStill = nil
        }
        let f = timer != nil ? frame(for: s) : nil
        if let b = item?.button {
            let size = CGFloat(min(36, max(16, p.iconSize)))
            if timer != nil, menuAnimates {
                let dark = b.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                b.image = TrioRenderer.bitmapImage(s, p, size: size, scale: b.window?.backingScaleFactor ?? 2, dark: dark, frame: f)
            } else {
                b.image = TrioRenderer.image(s, p, size: size, frame: nil)
            }
            if b.title != text {     // render runs many times a second while animating; only touch the button when something changed
                b.title = text
                b.imagePosition = text.isEmpty ? .imageOnly : .imageLeft
            }
            let label = accessibilityText(s)
            if label != lastLabel {
                lastLabel = label
                b.setAccessibilityLabel(label)
                b.toolTip = label
            }
        }
        // The Dock redraws a full tile, so it runs at half the menu bar's frame rate.
        if let v = dockView, !dockAnimates || Date().timeIntervalSince(lastDockFrame) > 0.09 {
            lastDockFrame = Date()
            v.image = TrioRenderer.dockImage(s, p, frame: dockAnimates ? f : nil)
            NSApp.dockTile.display()
        }
    }

    private func menuText(_ s: TrioState) -> String {
        let p = s.power, prefs = model.trio
        let top = TrioRules.topIndicator(charging: p.charging, plugged: p.plugged, showPercentage: prefs.showPercentage,
                                         showChargingIndicator: prefs.showChargingIndicator, percentageWhenConnected: prefs.percentageWhenConnected)
        return TrioRules.sideText(present: p.present, percent: p.percent, plugged: p.plugged, charging: p.charging,
                                  minutesToFull: p.minutesToFull, minutesToEmpty: p.minutesToEmpty, top: top,
                                  showPercentWhileCharging: prefs.showPercentWhileCharging, showPercentage: prefs.showPercentage,
                                  percentInMiddle: prefs.percentInMiddle, showTime: prefs.showTimeRemaining)
    }

    private func accessibilityText(_ s: TrioState) -> String {
        let battery = s.power.present ? "Battery \(s.power.percent)%\(s.power.charging ? ", charging" : s.power.plugged ? ", on power" : "")" : "No battery"
        let net: String = switch s.net.kind {
        case .wifi(let b): "Wi-Fi \(s.net.ssid ?? ""), \(b) bars"
        case .ethernet: "Ethernet"
        case .hotspot: "Personal Hotspot"
        case .noInternet: "No internet"
        case .notAssociated: "Wi-Fi not connected"
        case .wifiOff: "Wi-Fi off"
        case .offline: "Offline"
        }
        let vol = s.audio.muted ? "Muted" : s.audio.volume.map { "Volume \(Int(($0 * 100).rounded()))%" } ?? "Volume unavailable"
        return "\(battery), \(net), \(vol)"
    }

    // MARK: Clicks

    @objc private func clicked(_ sender: NSStatusBarButton) {
        let e = NSApp.currentEvent
        if e?.type == .rightMouseUp || e?.modifierFlags.contains(.control) == true { showMenu() } else { togglePanel() }
    }

    func togglePanel() {
        if popover.isShown { popover.performClose(nil); return }
        showPanel()
    }

    func showPanel() {
        guard !popover.isShown else { return }
        let anchor: NSView
        let rect: NSRect
        if let button = item?.button, button.window?.isVisible == true {
            anchor = button
            rect = button.bounds
        } else if let window = NSApp.windows.first(where: { $0.isVisible && $0.styleMask.contains(.titled) && !($0 is NSPanel) }),
                  let content = window.contentView {
            anchor = content
            rect = NSRect(x: content.bounds.midX, y: content.isFlipped ? 32 : content.bounds.maxY - 32, width: 1, height: 1)
        } else {
            openPanelWhenWindowIsReady = true
            WindowOpener.open("main")
            return
        }
        system.refreshAll(); system.refreshBluetooth()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: rect, of: anchor, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func showMenu() {
        let m = NSMenu()
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
        let title = NSMenuItem(title: "BalDente \(v)", action: nil, keyEquivalent: ""); title.isEnabled = false
        m.addItem(title)
        m.addItem(.separator())
        let status = NSMenuItem(title: "\(model.headline) · \(model.target.label) \(model.target.upper)%", action: nil, keyEquivalent: ""); status.isEnabled = false
        m.addItem(status)
        m.addItem(withTitle: model.topUpMenuTitle, action: #selector(menuTopUp), keyEquivalent: "").target = self
        let zones = NSMenuItem(title: "Zone", action: nil, keyEquivalent: ""), sub = NSMenu()
        let auto = sub.addItem(withTitle: "Automatic", action: #selector(menuPinZone(_:)), keyEquivalent: ""); auto.target = self
        auto.state = model.config.overrideZone == nil ? .on : .off
        for z in model.config.zones {
            let i = sub.addItem(withTitle: "\(z.name) (\(z.upper)%)", action: #selector(menuPinZone(_:)), keyEquivalent: "")
            i.target = self; i.representedObject = z.name; i.state = model.config.overrideZone == z.name ? .on : .off
        }
        zones.submenu = sub
        m.addItem(zones)
        m.addItem(.separator())
        m.addItem(withTitle: "Open Dashboard", action: #selector(openDashboard), keyEquivalent: "d").target = self
        m.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        m.addItem(.separator())
        m.addItem(withTitle: "Quit BalDente", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item?.menu = m
        item?.button?.performClick(nil)
        item?.menu = nil
    }

    @objc private func menuTopUp() { model.toggleTopUp() }
    @objc private func menuPinZone(_ i: NSMenuItem) { model.config.overrideZone = i.representedObject as? String }
    @objc func openDashboard() { popover.close(); model.go(.overview); WindowOpener.open("main") }
    @objc func openSettings() { popover.close(); model.appearance.compact = false; model.go(.settings); WindowOpener.open("main") }
    func openReadyBy() { popover.close(); model.openReadyBy(); WindowOpener.open("main") }
}

extension StatusItemController: NSPopoverDelegate {
    func popoverDidShow(_ notification: Notification) { model.panelOpen = true; model.readMacLimitIfStale(maxAge: 5) }
    func popoverDidClose(_ notification: Notification) { model.panelOpen = false }
}
