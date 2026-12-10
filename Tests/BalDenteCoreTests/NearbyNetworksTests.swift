import XCTest
@testable import BalDenteCore

@MainActor
final class NearbyNetworksTests: XCTestCase {
    private let link = NearbyNetworks.Link(interface: "en0", ssid: "Home", bssid: nil, locationAllowed: true)
    private let cached = NearbyNetwork(ssid: "Cached", rssi: -55, secured: true)
    private let live = NearbyNetwork(ssid: "Live", rssi: -48, secured: true)

    func testRankingMergesRadiosAndKeepsConnectedNetworkFirst() {
        let home = NearbyNetwork(ssid: "Home", rssi: -85, secured: true)
        let a = NearbyNetwork(ssid: "A", rssi: -50, secured: true)
        let b = NearbyNetwork(ssid: "B", rssi: -50, secured: false)
        let weak = NearbyNetwork(ssid: "A", rssi: -70, secured: true)
        let hidden = NearbyNetwork(ssid: "", rssi: -45, secured: true)
        XCTAssertEqual(NearbyNetwork.ranked([weak, b, hidden, a, home], connected: "Home"), [home, a, b])
    }

    func testFirstPaintCoalescingFreshnessAndManualRefresh() async {
        var count = 0, time = 0.0
        var finish: CheckedContinuation<[NearbyNetwork], Never>?
        let (starts, signal) = AsyncStream<Void>.makeStream()
        var iterator = starts.makeAsyncIterator()
        let store = NearbyNetworks(cached: { _ in [self.cached] }, active: { _ in
            count += 1
            if count == 1 {
                return await withCheckedContinuation { finish = $0; signal.yield(()) }
            }
            return [self.live]
        }, now: { time })
        XCTAssertNil(store.update(link: link, visible: false))
        let first = store.update(link: link, visible: true)
        _ = await iterator.next()
        XCTAssertEqual(store.rows, [cached])
        store.update(link: link, visible: false)
        store.update(link: link, visible: true, refresh: true)
        finish?.resume(returning: [live])
        await first?.value
        XCTAssertEqual(store.rows, [live])
        XCTAssertNil(store.update(link: link, visible: true))
        XCTAssertEqual(count, 1)
        await store.update(link: link, visible: true, refresh: true)?.value
        time = 31
        await store.update(link: link, visible: true)?.value
        XCTAssertEqual(count, 3)
    }

    func testOldLinkCannotOverwriteNewLinkAndFailurePreservesCachedRows() async {
        let (starts, signal) = AsyncStream<Void>.makeStream()
        var iterator = starts.makeAsyncIterator()
        var finish: CheckedContinuation<[NearbyNetwork], Never>?
        let new = NearbyNetworks.Link(interface: "en0", ssid: nil, bssid: nil, locationAllowed: false)
        let store = NearbyNetworks(cached: { link in link == new ? [self.cached] : [] }, active: { link in
            if link == new { throw CocoaError(.fileReadUnknown) }
            return await withCheckedContinuation { finish = $0; signal.yield(()) }
        })
        let first = store.update(link: link, visible: true)
        _ = await iterator.next()
        store.update(link: new, visible: true)
        finish?.resume(returning: [live])
        await first?.value
        XCTAssertTrue(store.failed)
        XCTAssertEqual(store.rows, [cached])
        store.update(link: nil, visible: false)
        XCTAssertEqual(store.rows, [])
    }
}
