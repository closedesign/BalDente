# BalDente — agent notes

Free, open-source BattOpt/AlDente alternative for macOS: battery charge limiting via SMC, with
Wi-Fi/location "zones" that switch limits automatically. Swift Package Manager project, no Xcode
project file. Not a git repo yet — if you add one, use `.gitignore` for `.build/` and `dist/`.

## Architecture (see `PLAN.md` for the live milestone list)
- `Sources/CSMC` (C) — raw AppleSMC read/write via IOKit. Low-level, security-sensitive.
- `Sources/BalDenteCore` (Swift) — config, zones, limiter policy, Wi-Fi detection, battery info,
  the daemon↔CLI/app wire protocol (`Protocol.swift`, `Client.swift`).
- `Sources/baldented` — root `LaunchDaemon` that actually applies the charge limit; listens on a
  Unix socket. This process runs as root.
- `Sources/baldente` — CLI client that talks to the daemon over the socket.
- `Sources/BalDenteApp` — SwiftUI app + AppKit status item. `Model.swift` is the single `@MainActor` state object.
  `MainWindow.swift` is the sidebar shell (search box, ⌘F, routes `SettingsPage` → page views). 7 pages: Overview, Zones, Charging + Schedules
  (both `ChargingPage(section:)`), Battery History, Menu Bar (`Trio/TrioSettingsView.swift`, tabs `MenuBarTab` incl. Status Panel) and Settings
  (`SettingsPageView` in `ConfigPages`, tabs `SettingsTab`: Appearance, System/Alerts/Data = `GeneralPage`, About). `Pages.swift` holds `SettingsPage`,
  the tabs, `resolveStored` (maps old `lastPage` names) and `SettingsIndex` (each entry names its page and tab; `Model.go` picks the tab from an anchor). `HistoryPage.swift` charts the daily log, shows the 80%-health projection, and offers export/reset (parsing, per-day dedupe, summary and projection math in `BalDenteCore/History.swift`, unit-tested); `CalendarReady.swift`
  sets Ready by from EventKit (event-driven, no polling; slot math in `ReadyPlan`). `Compact.swift` is the dense alternative layout. `Tutorial.swift` has the first-run intro sheet and What's New; `GuidedTour.swift` is the spotlight tour (steps point at
  `settingAnchor`/`tourAnchor` ids; anchors use `transformAnchorPreference` so a group's anchor doesn't hide its rows'). Add a tour step by anchoring the view and adding a `TourStep`. `Trio/` also has the status item controller, renderer, panel and system monitor.
- Helper-side extras (all behind new `baldented` commands, so they need a helper update): `Tasks.swift` (`ScheduledTask` recurrence math, `TaskBook`, wire format; daemon runs due tasks in `runDueTasks`, history in `taskLog`), sleep hooks (`Hooks.swift`: C callbacks must live outside `main.swift`), `MagSafeLED` (`ACLC`), `LeaveTime` (travel time; slots always store *leave* times and `ChargeSchedule.travelMinutes` is display metadata only).
  App-side: `AutoDischarge.swift`, `AutomationURL.swift` (`baldente://`, parsed in Core, run by `Model.run`), `AutomationState.swift` (`baldente get`), `ReadyPreview.swift` (Overview "Leaving" card), `PowerFlow.swift`, `AutomationCards.swift` (Sleep, Schedule, LED cards).
- Keeping users informed (all UI-free, unit-tested in Core): `Onboarding.swift` (defaults explainer read from `Config()`/`HeatLimit`,
  the "80% everywhere" preset, the hold hint, `TutorialVersion`), `HabitPlanner.swift` (unplug history in `habits.json`, suggestion math), `NetworkHints.swift` (unknown Wi-Fi seen often → "add it to a zone?", `network-habits.json`),
  `Activity.swift` (`ChangeEvent` wording + `NotifyCategory`, the Recent changes log in `activity.json`), `WhatsNew.swift` (CHANGELOG section parser),
  `ZoneWear.swift` (hours above 80% per zone in `zone-wear.json`, sampled on `refreshStatus`, saved every 10 min; `WearSuggestion`), `LimitPause` in `Onboarding.swift` (timed Travel Mode, no helper change).
- `Sources/smcprobe` — standalone probe (`swift run smcprobe`) for discovering which SMC keys this
  Mac exposes and whether they're writable as a normal user. Run this first on unfamiliar hardware
  before assuming a backend works.

History summaries use every reading in the visible period. Calibration comparisons use the full log so neighboring dates survive a period boundary. HistoryPeriod groups readings and calibration events in the local calendar. Downsample each chart series only after filtering missing values. Reuse the prepared settings search index across queries.

Wi-Fi scans are user-triggered. NearbyNetworks serializes active scans, publishes the CoreWLAN cache first and reuses successful results for 30 seconds on the same link and permission state.

## Build / test
```bash
swift build                 # debug build of all targets
swift test                  # BalDenteCoreTests (pure logic only; see Gotchas for the scratch-path flag)
swift run smcprobe          # probe SMC keys on this Mac
./make_app.sh               # build release, assemble dist/BalDente.app, ad-hoc codesign
./make_app.sh --dmg         # also build dist/BalDente.dmg
./install.sh                # build, install to /Applications, launch (kills running instance first)
```
There's no Xcode project — everything goes through `swift build`/`swift test` or the shell scripts.

## Adding or changing a setting (keep search working)
1. Add the row with `SettingRow`/`SettingsGroup` (they call `.settingAnchor(title)` so search can scroll to and flash them).
2. Add a matching `SettingsIndex` entry in `Pages.swift`; its title must equal the row title (or set `anchor:`).
3. Ranking logic is `BalDenteCore/SettingsSearch.swift` and is unit-tested; keep UI-free logic in Core.

## Keep every doc in sync (every change, no exceptions)
For each user-visible change, update in the same commit: `README.md` (features, Automation, Zones, defaults), `CHANGELOG.md` + `VERSION`,
`SettingsIndex` in `Pages.swift` (search entries/subtitles), the tutorial/tour/What's New text (`Tutorial.swift`, `GuidedTour.swift`),
Battery Health Advisor tips if advice changed, `SECURITY.md`/`CONTRIBUTING.md` if the helper or workflow changed, `PLAN.md`, and this file. Then
`swift build`, `swift test --scratch-path`, `./install.sh`, and commit with the version in the message.

## Announcing changes
- Every limit change goes through `Model.announce(ChangeEvent)`: it always appends to Recent changes and notifies unless that category is muted.
  Add new wording to `ChangeEvent` (Core), not ad-hoc `notify` calls. Habit and zone suggestions only suggest; never apply a schedule or add a network without the user's tap.
  Habit notifications carry Accept/Not now actions (`Model` is the `UNUserNotificationCenter` delegate); they act only if the notification's
  `signature` still matches the current suggestion.
- What's New reads this version's `## <version>` section of `CHANGELOG.md` (copied into the bundle by `make_app.sh`); keep its entries as `- ` bullets.
- Bump `TutorialVersion.current` only when the tour changes enough to re-show it to people who saw the old one.

## Versioning
- The version lives in the `VERSION` file (read by `make_app.sh`; the build number is the git commit count). **Bump it after every major change**
  (a new feature, a user-visible behavior change, or a notable fix), add a matching `## <version>` heading to `CHANGELOG.md`, and say so in the commit.
- We are pre-1.0 on purpose: stay on `0.x` (bump the minor for features and big fixes, e.g. 0.5 to 0.6). Tag releases `v<version>` and publish them as GitHub
  pre-releases until the "Road to 1.0" list in `CHANGELOG.md` is done: a week of daily use without a charging bug, and a clean install/update/uninstall
  of the helper on a fresh account. (Notarization and the multi-Mac test gates were dropped on purpose; don't add them back.)

## README upkeep (do this every time)
- **Whenever you add, change or remove a user-visible feature or setting, update `README.md` in the same change** (the "All features" list, and
  "Zones" if it touches zones), plus `CHANGELOG.md`. The README is the public sales page (github.com/closedesign/BalDente); keep claims true to the code.
- Keep the **Zones** section highlighted: zone switching by Wi-Fi or saved place is the headline feature, and it is free here whereas other
  battery limiters usually charge for it. Don't make claims about specific competitors' features that can't be verified.
- Defaults to state accurately: a fresh install ships zones **Home 80%/75%**, School 80%/75%, Travel 100%/95%, and "Everywhere else" 80%/75%
  (`Config.init` in `BalDenteCore/Zones.swift`), so out of the box charging is limited to 80%. Heat Protection defaults to 35 °C (range 30–60, `BalDenteCore/HeatLimit.swift`).
- Donate buttons (Ko-fi, Buy Me a Coffee: `SupportLinks` in `ConfigPages.swift`) appear on About, Overview and the compact layout, and in the README and
  `.github/FUNDING.yml`. Keep them in sync if the handles change (both are `closedesign`).
- Screenshots live in `docs/images/`; retake them when a page's look changes noticeably (no real Wi-Fi names, no helper-update banner).

## Performance rules (priority for this app)
- Measured costs (keep them in mind): the settings window used to burn 25-50% of a core because the aurora background was a SwiftUI `TimelineView`
  (it re-evaluated every glass card per frame). It is now Core Animation layers (`DriftingGlow` in `Theme.swift`); never animate SwiftUI state per frame
  in the window. The menu bar animation draws a cached bitmap (`TrioRenderer.bitmapImage`) at 8-16 fps, scaled by the speed setting; avoid `setShadow`
  blur and per-frame font creation in `TrioRenderer`. Network polling must not spawn processes every poll (`cachedGateway`).
- Profile with `sample <pid> 5 -file out.txt` and `ps -o cputime= -p <pid>` deltas over 30 s, with the window closed and open, and with
  `BALDENTE_TEST_CHARGING=1` for the animation. Closing the window must not quit the app (`AppDelegate`).
- Never swap a SwiftUI `Image` per frame inside a page: it re-lays out the whole page (every `MasonryLayout` card). Animated previews draw into
  a fixed-size layer (`LiveIconView` in `TrioSettingsView.swift`); that change took the Icon page from ~40% to ~5% CPU while charging.
- One deliberate exception: `refreshStatus` re-reads the macOS limit (`pmset`) at most once a minute, only while the window or panel is visible
  (`readMacLimitIfStale`); the main paths are events (leaving System Settings, panel open, window key). Don't widen it.
- No new timers or polling. Use notifications/events that already arrive; piggyback on `Model.refreshStatus` (20 s) or
  the once-a-day log. The only fast timer is the charging animation (20 fps), which stops when not charging, the display
  sleeps, or Reduce Motion is on. Only touch `NSStatusBarButton` properties when the value changed.
- Never talk to the daemon on the main thread: use `Model.cmd(_:)` / `refreshStatus()` (serial `daemonQueue`).
- Don't change `baldented` unless necessary: any change forces users to reinstall the helper (password prompt). That includes any edit to `BalDenteCore`
  (even a string in `Activity.swift`): the helper links Core and `Installer.outdated` compares the binary's SHA-256. Keep app-only changes in `BalDenteApp`.
- Screenshots of the running app: capture by window id (`screencapture -l<id>`) without making it frontmost; activating it steals the user's typing.

## Layout rules
- Buttons use `.buttonStyle(.liquid)` / `.liquidProminent` / `.liquid(.circle)` (`LiquidButtonStyle` in `LiquidControls.swift`), not Apple's `.glass`; Menus keep `.glassProminent`. Sidebar selection is one `matchedGeometryEffect` lens in the row's background: never draw it in a `GlassEffectContainer` overlay (it hid the label).
- `SettingRow` uses `RowControlLayout` (control beside the label, or under it when the label would get under 230pt); pages of cards use `MasonryLayout` (1-3 columns).
  Rules live in Core (`RowLayoutRule`, `ColumnRule`) so they're tested. The window has no minimum size; the sidebar goes icon-only under 520pt.
- Status panel: never `.mask` its ScrollView (off-screen rendering makes the popover's glass flip light/dark while scrolling); use
  `scrollEdgeEffectStyle`/`scrollEdgeEffectHidden`. Height cap and "More" hint math live in `PanelHeightRule` (Core).
- The helper banner is a `safeAreaInset` on the page ScrollView. Stacked above it, the ScrollView's square clip edge cut into the banner's rounded glass.
- Use `Color.primary` (not `.white`) for overlays so Light/Dark/System themes work.

## Gotchas
- With the CHIE backend macOS keeps reporting "AC Power" while the charger is held off, so `power.plugged` is reliable;
  older keys report "Battery Power" when held (`Model.onBattery` handles both).
- The menu bar animation only plays when macOS says *charging*; at the limit it is idle by design.
- `swift test` can fail to code-sign inside ~/Desktop (Finder xattrs). Use `swift test --scratch-path <dir outside Desktop>`.
- Launching the debug binary from a shell crashes (Bluetooth TCC); wrap it in a throwaway .app with its own bundle id and start
  it with `open -n --env BALDENTE_TEST_CHARGING=1 …` (that env var forces the charging animation).
- The adapter backends cut power, so any "pause" (heat, discharge) runs the Mac from the battery. Heat holds stop at `HeatLimit.chargeFloor` (20%); without that a warm Mac drained to 5% while plugged in.
- The heat-limit range (30–60 °C) and default (35 °C) live in `BalDenteCore/HeatLimit.swift` and are shared with `baldented`; changing them means users must update the helper.
- Zone names must be unique and not reserved ("Default", "Top Up", "Travel Mode", "manual"); use `Model.addZone()`, and the zone editor calls
  `Model.fixZoneName` on close. Tiles mark the active zone by `target.zoneID`, not by label.
- Sailing is opt-in (`Config.sailing`, off by default). With it off the app sends `Target.sending(sailing:)` (resume = limit - 1) to the helper and `Model.target` holds that enforced level; zones keep their saved `lower`. No helper change. Use `ResumeLevel.effective`/`Zone.showing` for any UI that shows a resume level.
- Pausing = cutting the adapter (`CHIE`); the pass-through keys (`bf*`, `CHTE`, `CH0B/C`) are missing or refused even for root on Mac16,1 / macOS 27.0.1, so the Mac runs from the battery while held. The helper only reports which `ChargeKeys.watched` read OK (`Status.chargeKeys`); the app announces once if that set changes. `LoadGuard` (helper, `loadguard on|off`) and the app-side `BatteryHold` (battery-hold.json) limit and show that cost.
- macOS's own charge limit (80/85/90/95) is the only real AC pass-through. BalDente reads it from `pmset -g battlimit` (`MacChargeLimit.parse`, `Model.readMacLimit` on events plus the visible-only once-a-minute backstop in Performance rules; `MacChargeLimit.read` rejects malformed output so it never reads as "no limit"). Read-only: there is no manual override any more. `MacChargeLimit.sending` sends a matching zone to the helper as upper 100 (no cut) while `Model.target` keeps the real limit; `remindMacLimit` only announces. Never write to macOS's setting.
- Labels sent to the helper go through `Target.wire` (Core); `baldented` applies the same function, so app and helper always agree on the label.
- A throwaway test bundle (even with `BALDENTE_DEMO=1`) reads and writes the real `~/Library/Application Support/BalDente/config.json`; back it up before UI tests that change limits.
- The Overview ring's markers are draggable (`BatteryRing.onLimitsChange`, math in `BalDenteCore/RingDrag.swift`); it commits once on release via `Model.setTargetLimits`.
- Habit unplugs are confirmed after a fresh status (`pendingUnplug`): with older SMC keys a held charger also reads as unplugged.

## Updates
- `UpdateCheck` (Core) parses GitHub releases; `UpdatesView`/`Updater.swift` (App) show it in About and do the install swap. Install only works when a release has a
  `BalDente.dmg` asset from `closedesign/BalDente` (attach `dist/BalDente.dmg` when publishing). Settings never live in the bundle, so replacing it is safe.
- Keep every persisted type decoding with `decodeIfPresent` defaults; `SettingsBackup.swift` snapshots config per version and `trackSettings` verifies after an update.

- New fields on `Status`/`LimiterState` must be optional or custom-decoded: an old helper must not make a new app think the helper is offline, and the reverse.
- Every new helper command parses fixed tokens with range checks (the socket buffer is 512 bytes); never decode JSON from the socket.
- Calibration steps live in `CalibrationRun` (Core, tested); the daemon only calls `advance`. Every start goes through `startCalibration()`, which clears `calibrateAt` and marks today's repeat run, so a plan can't fire a second calibration after a manual one.
- Helper decisions that depend on whether the battery is actually charging (stay awake, LED, sleep cut) live in `HelperPolicy` (Core, tested), fed by
  `BatteryInfo.charging` (IOKit `IsCharging`, nil on old data). That's what makes them respect macOS's own limit, which the helper can't see otherwise.
- Scheduled tasks never set the limit (zones own it and the app re-sends it every refresh). The LED key is only written once the user picks a mode (`lastLED`).
- `PlacePicker.swift` is the MapKit sheet behind the zone editor's "Choose on map…" (edits a draft, writes `Zone.place` on Save; search uses MKLocalSearch, no extra permission).
- `baldente://zone/<name>` pins an existing zone only (`Model.run`); Settings > General has Copy list / Copy command path for Shortcuts. `AppIntents` need Xcode's metadata step, which SwiftPM does not run, so Shortcuts works through `baldente://` and the CLI instead.

## Battery data
- Health % = `NominalChargeCapacity / DesignCapacity` (what System Settings shows; `FullChargeCapacity` reads ~2 points lower). Legacy keys are fallbacks only.
- `daily-log.csv` is one row per day; `HealthHistory.parse` keeps the last row of any duplicated day. `Model.resetHistory()` also clears the
  `lastLogDay`/`healthBaseline*` defaults, so use it instead of deleting the file by hand.

## Permissions
Calendar access (`NSCalendarsFullAccessUsageDescription` in `make_app.sh`) is used only for the start time of the next timed event
when "Calendar Ready by" is on. Don't widen it without updating those strings.

## Safety-critical surface — read before touching
- **`baldented` runs as root** via `SMAppService`/LaunchDaemon. Anything it does — socket
  handling, parsing client input, applying SMC writes — is privileged-process code. Treat its
  input parsing as untrusted even though the only client today is the local CLI/app.
- **SMC writes can affect charging/thermal behavior on real hardware.** Don't guess at key
  semantics or add new write paths without checking `PLAN.md`'s findings on legacy vs. firmware
  backends first. Prefer reads and `smcprobe` experiments over blind writes when exploring.
- The app requests `NSLocation*UsageDescription` for Wi-Fi/zone detection — don't widen location
  usage beyond zone switching without updating the Info.plist strings in `make_app.sh` to match.
- `make_app.sh` ad-hoc codesigns (`codesign --sign -`); that's expected for local dev, not a bug.
- Reference projects named in `PLAN.md` (`actuallymentor/battery`, `charlie0129/batt`,
  `mhaeuser/Battery-Toolkit`) are license-encumbered (GPL) or source-unavailable (BattOpt) — read
  them for ideas only, never copy code without checking the license first.

## Conventions
- Small, flat files per concern (`Backend.swift`, `BatteryInfo.swift`, `Zones.swift`, etc.) rather
  than one large module — keep new code in a similarly-scoped file instead of growing an existing
  one indefinitely.
- No external dependencies today (`Package.swift` has none) — don't add one without a clear reason;
  this is a small, auditable system-level tool.
- Tests live in `Tests/BalDenteCoreTests` and currently cover pure logic (zones, the Trio status
  icon renderer) rather than anything that touches real SMC hardware or root privileges — follow
  that pattern (keep hardware/privileged code thin and test the logic around it).

## Working with the user
- Ask a short question (AskUserQuestion) when a decision is genuinely theirs: behavior/UX choices, anything touching `baldented`/SMC, permissions. Don't ask about things the code or this file answers.
- After finishing a task, suggest 1-3 concrete feature ideas that fit the app's goals (battery longevity, zones, performance). Don't build them unasked.
- Aim for quality over minimal diffs: when you touch a feature, check the neighbouring edge cases (empty data, duplicates, first run) and add a unit test for new Core logic.

## Keeping this file useful (read at the end of every task)
- Add what a future session would otherwise have to rediscover: a gotcha that cost time, a decision and its reason, a changed workflow. One or two lines, in the section it belongs to.
- Remove what is now false, fixed, or irrelevant: a gotcha whose bug is gone, a file list entry for something renamed, a test list that drifted. Stale notes mislead more than missing ones.
- Be careful deleting: only remove an item after confirming it's wrong or obsolete (grep/read the code). If unsure, keep it and mark it "(unverified)".
- Keep it short. Don't record things the code or filenames already make obvious, or one-off task history.

## Saving tokens
- Work inline; don't spawn subagents for a codebase this small. Use `grep -n`/`sed -n` ranges instead of reading whole files, and only read files you'll edit.
- Batch related edits into one Python/Edit pass, then one `swift build`; run `swift test` once at the end.
- Don't re-read files you just edited, don't re-run passing builds, and keep command output short (`| tail`, `grep error:`).
- UI check: one scaled `app_screenshot` of the throwaway bundle, not many. Background clicks on overlay buttons can arrive as
  "raw input" and fire twice (an extra mouse-up), so a tour that skips steps under test is the tool, not the app; prefer AXPress (element_index).
- Prefer `/compact` or a fresh session between unrelated tasks.

## Model guidance for agents working in this repo
- **Sonnet 5.5 (default)** for most work here: implementing milestones from `PLAN.md`, SwiftUI
  view code in `BalDenteApp`, the CLI/daemon protocol, zone logic, tests, build script tweaks.
  This is a small, well-scoped codebase — straight-line edits don't need a heavier model.
- **Opus 5.5** when a task needs more deliberation before writing code:
  - Designing the `baldented` ↔ `baldente`/`BalDenteApp` wire protocol or socket security model
    (it's root-privileged — mistakes here are a local-privilege-escalation surface).
  - New SMC backend logic (legacy vs. firmware-limit keys) where getting it wrong risks battery
    health or thermal behavior on real hardware, not just a bug to fix later.
  - Packaging/signing/entitlements decisions (`SMAppService` registration, notarization,
    `LaunchDaemon` plist) where a wrong call is awkward for users to recover from.
  - Cross-cutting refactors that touch `CSMC` C code, `BalDenteCore`, and the daemon together.
- Either model: run `swift build` and `swift test` after non-trivial changes before reporting
  done — this is a compiled Swift project, not something you can eyeball-verify. For anything
  touching `baldented`/SMC, prefer testing on `smcprobe` output or the CLI against a locally
  running daemon over assuming the change is correct from reading the code.
