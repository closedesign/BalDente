import Combine
import Foundation

public struct NearbyNetwork: Identifiable, Equatable, Sendable {
    public let ssid: String
    public let rssi: Int
    public let secured: Bool
    public var id: String { ssid }
    public var bars: Int { rssi >= -55 ? 4 : rssi >= -65 ? 3 : rssi >= -75 ? 2 : 1 }

    public init(ssid: String, rssi: Int, secured: Bool) {
        self.ssid = ssid
        self.rssi = rssi
        self.secured = secured
    }

    public static func ranked(_ radios: [Self], connected: String?) -> [Self] {
        var strongest: [String: Self] = [:]
        for radio in radios where !radio.ssid.isEmpty {
            if let old = strongest[radio.ssid], old.rssi >= radio.rssi { continue }
            strongest[radio.ssid] = radio
        }
        return strongest.values.sorted { lhs, rhs in
            if (lhs.ssid == connected) != (rhs.ssid == connected) { return lhs.ssid == connected }
            if lhs.rssi != rhs.rssi { return lhs.rssi > rhs.rssi }
            return lhs.ssid < rhs.ssid
        }
    }
}

/// An expanded list shares one radio scan across repeated opens. Changing network or losing
/// permission invalidates its results even if CoreWLAN is still finishing a synchronous scan.
@MainActor
public final class NearbyNetworks: ObservableObject {
    public struct Link: Equatable, Sendable {
        public let interface: String
        public let ssid: String?
        public let bssid: String?
        public let locationAllowed: Bool
        public init(interface: String, ssid: String?, bssid: String?, locationAllowed: Bool) {
            self.interface = interface
            self.ssid = ssid
            self.bssid = bssid
            self.locationAllowed = locationAllowed
        }
    }

    @Published public private(set) var rows: [NearbyNetwork] = []
    @Published public private(set) var scanning = false
    @Published public private(set) var failed = false

    private let cached: (Link) async -> [NearbyNetwork]
    private let active: (Link) async throws -> [NearbyNetwork]
    private let now: () -> TimeInterval
    private var link: Link?
    private var generation = 0
    private var visible = false
    private var lastSuccess: TimeInterval?
    private var worker: Task<Void, Never>?

    public init(cached: @escaping (Link) async -> [NearbyNetwork], active: @escaping (Link) async throws -> [NearbyNetwork],
                now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.cached = cached
        self.active = active
        self.now = now
    }

    @discardableResult
    public func update(link: Link?, visible: Bool, refresh: Bool = false) -> Task<Void, Never>? {
        self.visible = visible
        if self.link != link {
            self.link = link
            generation += 1
            lastSuccess = nil
            rows = []
            failed = false
            scanning = false
        }
        guard let link, visible else { return nil }
        if !refresh, let lastSuccess, now() - lastSuccess < 30 { return nil }
        guard worker == nil else { scanning = true; return worker }
        scanning = true
        failed = false
        let requested = generation
        worker = Task {
            if rows.isEmpty {
                let snapshot = await cached(link)
                if generation == requested { rows = snapshot }
            }
            if generation == requested, self.visible {
                do {
                    let result = try await active(link)
                    if generation == requested {
                        rows = result
                        lastSuccess = now()
                    }
                } catch {
                    if generation == requested { failed = true }
                }
            }
            worker = nil
            scanning = false
            if generation != requested { await update(link: self.link, visible: self.visible)?.value }
        }
        return worker
    }
}
