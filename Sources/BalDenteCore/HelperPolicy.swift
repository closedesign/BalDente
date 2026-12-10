import Foundation

/// Small decisions the helper makes every tick, kept here so they're unit-tested. They all account for macOS's own charge limit:
/// a zone macOS holds is sent to the helper as "no limit" (upper 100), so the helper sees the charger on but the battery not charging.
public enum HelperPolicy {
    /// "Stay awake until the limit": keep the Mac awake only while it is really charging toward the limit.
    /// `charging` is nil when unknown (older Macs), which keeps the old behaviour.
    public static func stayAwake(option: Bool, enabled: Bool, plugged: Bool, wantAdapter: Bool, charging: Bool?,
                                 percent: Int, upper: Int) -> Bool {
        option && enabled && plugged && wantAdapter && (charging ?? true) && percent < upper
    }

    /// MagSafe LED "Show the limit": holding (green) when the charger is cut or the battery has stopped taking charge
    /// (macOS's limit or full), charging colour otherwise. A heat hold isn't "at the limit".
    public static func ledHolding(wantAdapter: Bool, charging: Bool?, heatHold: Bool) -> Bool {
        !heatHold && (!wantAdapter || charging == false)
    }

    /// "Stop charging when sleeping" cuts the charger so it can't creep past the limit overnight. Not needed when there is no
    /// limit for the helper to protect (upper 100: Travel Mode, or a zone macOS's firmware limit holds even while asleep).
    public static func cutForSleep(option: Bool, taskActive: Bool, plugged: Bool, percent: Int, upper: Int, floor: Int) -> Bool {
        option && !taskActive && plugged && upper < 100 && percent > floor && percent < 100
    }
}
