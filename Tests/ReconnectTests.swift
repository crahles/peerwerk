import NetworkExtension
import XCTest
@testable import Peerwerk

final class ReconnectTests: XCTestCase {
    private let id = UUID()
    private let drop = NSError(domain: NEVPNConnectionErrorDomain, code: NEVPNConnectionError.unrecoverableNetworkChange.rawValue)

    @MainActor
    func testPreferenceIsIndependentAndOnlyOptInPersists() async throws {
        let suite = "ReconnectTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = TunnelStore(defaults: defaults)
        XCTAssertFalse(store.reconnectOnDrop)
        store.setLaunchTunnel(id)
        store.setReconnectOnDrop(true)
        let next = TunnelStore(defaults: defaults)
        XCTAssertTrue(next.reconnectOnDrop)
        XCTAssertNil(next.pendingReconnect)
        next.setReconnectOnDrop(false)
        XCTAssertFalse(TunnelStore(defaults: defaults).reconnectOnDrop)
        XCTAssertEqual(next.launchTunnelID, id)
    }

    func testOnlyEstablishedTunnelCanRetry() {
        var policy = ReconnectPolicy()
        let other = UUID()
        policy.observe([id: .connecting], eligible: [id])
        XCTAssertNil(policy.schedule(id, after: drop))
        policy.observe([id: .connected], eligible: [id])
        policy.observe([id: .disconnecting], eligible: [id])
        policy.observe([id: .disconnected], eligible: [id])
        XCTAssertNil(policy.schedule(other, after: drop))
        XCTAssertEqual(policy.schedule(id, after: drop), .seconds(3))
        XCTAssertFalse(policy.takePending(other))
        XCTAssertEqual(policy.pending, id)
        XCTAssertTrue(policy.takePending(id))
        XCTAssertFalse(policy.takePending(id))
    }

    func testManualStopAndCancellationDisarmSession() {
        var policy = ReconnectPolicy()
        policy.observe([id: .connected], eligible: [id])
        policy.stop(id)
        XCTAssertNil(policy.schedule(id, after: drop))
        policy.observe([id: .connected], eligible: [id])
        XCTAssertNotNil(policy.schedule(id, after: drop))
        policy.stop(id)
        XCTAssertFalse(policy.takePending(id))
        XCTAssertNil(policy.schedule(id, after: drop))
    }

    func testCleanStopAndPermanentErrorsDoNotRetry() {
        let errors: [Error?] = [
            nil, URLError(.cancelled),
            NSError(domain: NEVPNErrorDomain, code: NEVPNError.configurationDisabled.rawValue),
            NSError(domain: NEVPNConnectionErrorDomain, code: NEVPNConnectionError.authenticationFailed.rawValue),
            NSError(domain: NEVPNConnectionErrorDomain, code: NEVPNConnectionError.configurationFailed.rawValue)
        ]
        for error in errors {
            var policy = ReconnectPolicy()
            policy.observe([id: .connected], eligible: [id])
            XCTAssertNil(policy.schedule(id, after: error))
            XCTAssertNil(policy.schedule(id, after: drop))
        }
    }

    func testRetryLimitSurvivesBriefConnectionsAndFailedStarts() {
        var policy = ReconnectPolicy()
        let now = ContinuousClock.now
        let failedStart = NSError(domain: NEVPNErrorDomain, code: NEVPNError.connectionFailed.rawValue)
        policy.observe([id: .connected], eligible: [id], now: now)
        for seconds in [3, 10, 30, 60, 120] {
            let error = seconds == 10 ? failedStart : drop
            XCTAssertEqual(policy.schedule(id, after: error, now: now + .seconds(2)), .seconds(seconds))
            XCTAssertTrue(policy.takePending(id))
            if seconds != 3 { policy.observe([id: .connected], eligible: [id], now: now) }
        }
        XCTAssertNil(policy.schedule(id, after: drop, now: now + .seconds(2)))
        XCTAssertNil(policy.pending)
    }

    func testStableConnectionResetsDelay() {
        var policy = ReconnectPolicy()
        let now = ContinuousClock.now
        policy.observe([id: .connected], eligible: [id], now: now)
        XCTAssertEqual(policy.schedule(id, after: drop, now: now), .seconds(3))
        XCTAssertTrue(policy.takePending(id))
        policy.observe([id: .connected], eligible: [id], now: now)
        policy.observe([id: .connected], eligible: [id], now: now + .seconds(50))
        XCTAssertEqual(policy.schedule(id, after: drop, now: now + .seconds(60)), .seconds(3))
    }

    func testRemovalDisablementOrAnotherConnectionCancelsRetry() {
        let other = UUID()
        let changes: [([UUID: NEVPNStatus], Set<UUID>)] = [
            ([:], []), ([id: .disconnected], []), ([id: .invalid], [id]),
            ([id: .disconnected, other: .connecting], [id, other]),
            ([id: .disconnected, other: .connected], [id, other]),
            ([id: .reasserting], [id])
        ]
        for (statuses, eligible) in changes {
            var policy = ReconnectPolicy()
            policy.observe([id: .connected], eligible: [id])
            XCTAssertNotNil(policy.schedule(id, after: drop))
            policy.observe(statuses, eligible: eligible)
            XCTAssertFalse(policy.takePending(id))
        }
    }
}
