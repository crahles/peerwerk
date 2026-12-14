import NetworkExtension
import XCTest
@testable import Peerwerk

// SwiftPM uses the in-memory editor, so these tests never install a VPN.
@MainActor
final class LaunchTunnelTests: XCTestCase {
    private func isolatedDefaults() throws -> UserDefaults {
        let suite = "LaunchTunnelTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        return defaults
    }

    private func profile(_ name: String) throws -> Profile {
        var profile = Profile.new()
        profile.name = name
        profile.address = "10.0.0.2/32"
        profile.peers[0].publicKey = try XCTUnwrap(Profile.new().publicKey)
        profile.peers[0].allowedIPs = "10.0.0.0/8"
        return profile
    }

    func testChoiceAppliesOnceOnNextLaunchAndSurvivesRename() async throws {
        let defaults = try isolatedDefaults()
        var chosen = try profile("Office")
        let other = try profile("Home")
        let idle: [UUID: NEVPNStatus] = [chosen.id: .disconnected, other.id: .disconnected]
        let first = TunnelStore(defaults: defaults)
        try await first.save(chosen)
        XCTAssertNil(first.launchTunnelID)
        first.setLaunchTunnel(chosen.id)
        XCTAssertNil(first.takeLaunchTarget(statuses: idle))

        chosen.name = "Work"
        let next = TunnelStore(defaults: defaults)
        try await next.save(chosen)
        try await next.save(other)
        XCTAssertEqual(next.selection, other.id)
        XCTAssertEqual(next.takeLaunchTarget(statuses: idle), chosen.id)
        XCTAssertNil(next.takeLaunchTarget(statuses: idle))
        next.setLaunchTunnel(nil)
        XCTAssertNil(TunnelStore(defaults: defaults).launchTunnelID)
    }

    func testDeletingChosenTunnelTurnsOffStartup() async throws {
        let defaults = try isolatedDefaults()
        let store = TunnelStore(defaults: defaults)
        let chosen = try profile("Office")
        let other = try profile("Home")
        try await store.save(chosen)
        try await store.save(other)
        store.setLaunchTunnel(chosen.id)
        await store.remove(other.id)
        XCTAssertEqual(store.launchTunnelID, chosen.id)
        await store.remove(chosen.id)
        XCTAssertNil(TunnelStore(defaults: defaults).launchTunnelID)
    }

    func testExternalRemovalDoesNotSelectReplacementWithSameName() async throws {
        let defaults = try isolatedDefaults()
        let chosen = try profile("Office")
        TunnelStore(defaults: defaults).setLaunchTunnel(chosen.id)
        let replacement = try profile(chosen.name)
        let next = TunnelStore(defaults: defaults)
        try await next.save(replacement)
        XCTAssertNil(next.takeLaunchTarget(statuses: [replacement.id: .disconnected]))
        XCTAssertNil(TunnelStore(defaults: defaults).launchTunnelID)
    }

    func testFailedLoadAndUnavailableKeychainPreserveChoiceWithoutRetry() async throws {
        let defaults = try isolatedDefaults()
        let chosen = try profile("Office")
        TunnelStore(defaults: defaults).setLaunchTunnel(chosen.id)
        let idle: [UUID: NEVPNStatus] = [chosen.id: .disconnected]
        for statuses in [nil, idle] {
            let next = TunnelStore(defaults: defaults)
            XCTAssertNil(next.takeLaunchTarget(statuses: statuses))
            XCTAssertEqual(next.launchTunnelID, chosen.id)
            try await next.save(chosen)
            XCTAssertNil(next.takeLaunchTarget(statuses: idle))
        }
    }

    func testExistingConnectionsAndTransitionsSkipStartupForEntireLaunch() async throws {
        let defaults = try isolatedDefaults()
        let chosen = try profile("Office")
        let other = UUID()
        TunnelStore(defaults: defaults).setLaunchTunnel(chosen.id)
        let idle: [UUID: NEVPNStatus] = [chosen.id: .disconnected, other: .disconnected]
        for id in idle.keys {
            for status in [NEVPNStatus.connecting, .connected, .disconnecting, .reasserting] {
                let next = TunnelStore(defaults: defaults)
                try await next.save(chosen)
                var statuses = idle
                statuses[id] = status
                XCTAssertNil(next.takeLaunchTarget(statuses: statuses))
                XCTAssertNil(next.takeLaunchTarget(statuses: idle))
                XCTAssertEqual(next.launchTunnelID, chosen.id)
            }
        }
    }
}
