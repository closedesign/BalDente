import CoreWLAN
import Foundation

struct NearbyNetwork: Identifiable, Equatable {
    let ssid: String
    let rssi: Int
    let secured: Bool
    let isCurrent: Bool
    var id: String { ssid }

    /// 0...4 bars from RSSI.
    var bars: Int { rssi >= -55 ? 4 : rssi >= -65 ? 3 : rssi >= -75 ? 2 : 1 }
}

enum WifiScan {
    /// One scan per call (blocks for a few seconds), so callers run it off the main thread and only when the user opens the list.
    static func nearby() -> [NearbyNetwork] {
        guard let iface = CWWiFiClient.shared().interface(), iface.powerOn() else { return [] }
        let current = iface.ssid()
        let found = (try? iface.scanForNetworks(withName: nil)) ?? iface.cachedScanResults() ?? []
        var best: [String: CWNetwork] = [:]
        for n in found {
            guard let name = n.ssid, !name.isEmpty else { continue }
            if let old = best[name], old.rssiValue >= n.rssiValue { continue }
            best[name] = n
        }
        return best.map { name, n in
            NearbyNetwork(ssid: name, rssi: n.rssiValue, secured: !n.supportsSecurity(.none), isCurrent: name == current)
        }
        .sorted { ($0.isCurrent ? 1 : 0, $0.rssi) > ($1.isCurrent ? 1 : 0, $1.rssi) }
    }
}
