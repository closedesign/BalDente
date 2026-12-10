import BalDenteCore
import CoreWLAN
import Foundation

enum WifiScan {
    @MainActor static func makeList() -> NearbyNetworks {
        NearbyNetworks(cached: { link in
            await Task.detached(priority: .userInitiated) {
                guard let iface = CWWiFiClient.shared().interface(withName: link.interface) else { return [] }
                return rows(iface.cachedScanResults() ?? [], connected: link.ssid)
            }.value
        }, active: { link in
            try await Task.detached(priority: .userInitiated) {
                guard let iface = CWWiFiClient.shared().interface(withName: link.interface), iface.powerOn() else {
                    throw CocoaError(.featureUnsupported)
                }
                return rows(try iface.scanForNetworks(withName: nil, includeHidden: false), connected: link.ssid)
            }.value
        })
    }

    private static func rows(_ networks: Set<CWNetwork>, connected: String?) -> [NearbyNetwork] {
        NearbyNetwork.ranked(networks.compactMap { network in
            guard let ssid = network.ssid else { return nil }
            return NearbyNetwork(ssid: ssid, rssi: network.rssiValue, secured: !network.supportsSecurity(.none))
        }, connected: connected)
    }
}
