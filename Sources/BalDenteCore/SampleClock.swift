import Foundation

/// One clock for the 20 s refresh samples, shared by `ZoneWear` and `BatteryHold` so both get the same step and timestamp
/// (two separate clocks would let one zero out the other's step).
public struct SampleClock: Equatable {
    public private(set) var last: Date?
    public init(last: Date? = nil) { self.last = last }

    /// What one sample changed. `step` is the seconds since the previous sample.
    public struct Result: Equatable {
        public var step: TimeInterval
        public var wearChanged: Bool
        public var holdChanged: Bool
    }

    /// Moves the clock to `now` and returns the seconds since the previous sample, or nil on the first sample.
    public mutating func advance(to now: Date) -> TimeInterval? {
        defer { last = now }
        guard let prev = last else { return nil }
        return now.timeIntervalSince(prev)
    }

    /// Advances the clock (always, so a gap while inactive isn't counted later) and, when `active`, records the same step into both stores.
    /// Returns nil when nothing was recorded (first sample or inactive).
    public mutating func sample(at now: Date, active: Bool, zone: String, percent: Int, held: Bool,
                                wear: inout ZoneWear, hold: inout BatteryHold, calendar cal: Calendar = .current) -> Result? {
        guard let step = advance(to: now), active else { return nil }
        let w = wear.record(zone: zone, percent: percent, elapsed: step, at: now, calendar: cal)
        let h = hold.record(held: held, elapsed: step, at: now, calendar: cal)
        return Result(step: step, wearChanged: w, holdChanged: h)
    }
}
