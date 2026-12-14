import XCTest
@testable import Peerwerk

final class PeerHealthTests: XCTestCase {
    let now = ContinuousClock.now
    let date = Date(timeIntervalSince1970: 10_000)
    var health = PeerHealth()

    private func sample(_ key: String, rx: Int = 0, handshake: Int = 0) -> String {
        "public_key=\(key)\nendpoint=192.0.2.1:51820\nrx_bytes=\(rx)\nlast_handshake_time_sec=\(handshake)\n"
    }

    private func check(_ runtime: String, _ seconds: Int) -> [PeerHealth.Attempt] {
        health.check(runtime, now: now + .seconds(seconds), date: date.addingTimeInterval(Double(seconds)))
    }

    func testQuietPeerGetsAProbeBeforeAnyWarning() {
        let runtime = sample("idle", rx: 100, handshake: 10_000)
        for t in stride(from: 0, to: 150, by: 15) { XCTAssertTrue(check(runtime, t).isEmpty) }
        XCTAssertEqual(check(runtime, 150), [.init(key: "idle", refreshEndpoint: false)])
        XCTAssertFalse(health.unreachable)
        let reply = sample("idle", rx: 192, handshake: 10_151)
        for t in stride(from: 165, through: 270, by: 15) { XCTAssertTrue(check(reply, t).isEmpty) }
        XCTAssertFalse(health.unreachable)
    }

    func testOnlyUnresponsivePeerGetsEndpointRefreshAndBackoff() {
        let lost = sample("lost")
        for t in stride(from: 0, through: 210, by: 15) {
            let other = sample("ok", rx: t + 5, handshake: 10_000)
            let attempts = check(t.isMultiple(of: 30) ? lost + other : other + lost, t)
            if t == 0 { XCTAssertEqual(attempts, [.init(key: "lost", refreshEndpoint: false)]) }
            else if t == 90 || t == 210 { XCTAssertEqual(attempts, [.init(key: "lost", refreshEndpoint: true)]) }
            else { XCTAssertTrue(attempts.isEmpty) }
            XCTAssertEqual(health.unreachable, t >= 90)
        }
        XCTAssertTrue(check(sample("lost", rx: 92, handshake: 10_220), 225).isEmpty)
        XCTAssertFalse(health.unreachable)
    }

    func testNoChecksWithoutEndpointOrCompleteSample() {
        let runtime = "private_key=secret\npublic_key=noEndpoint\nrx_bytes=0\nlast_handshake_time_sec=0\n" +
            "public_key=partial\nendpoint=192.0.2.1:1\nrx_bytes=bad\n"
        XCTAssertTrue(check(runtime, 0).isEmpty)
        XCTAssertFalse(health.unreachable)
    }

    func testSleepOrMonitoringGapRequiresNewEvidence() {
        let runtime = sample("remote")
        _ = check(runtime, 0)
        XCTAssertEqual(check(runtime, 600), [.init(key: "remote", refreshEndpoint: false)])
        XCTAssertFalse(health.unreachable)
    }

    @MainActor
    func testMonitoringIsIndependentAndOffByDefault() async throws {
        let suite = "PeerHealthTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = TunnelStore(defaults: defaults)
        XCTAssertFalse(store.recoverPeers)
        store.setRecoverPeers(true)
        let next = TunnelStore(defaults: defaults)
        XCTAssertTrue(next.recoverPeers)
        XCTAssertFalse(next.reconnectOnDrop)
        next.setRecoverPeers(false)
        XCTAssertFalse(TunnelStore(defaults: defaults).recoverPeers)
    }
}
