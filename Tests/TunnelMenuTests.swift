import NetworkExtension
import XCTest
@testable import Peerwerk

final class TunnelMenuTests: XCTestCase {
    func testActionsMatchTheDisplayedIntent() {
        XCTAssertEqual(NEVPNStatus.disconnected.action, .connect)
        XCTAssertEqual(NEVPNStatus.invalid.action, .connect)
        XCTAssertEqual(NEVPNStatus.connecting.action, .cancel)
        XCTAssertEqual(NEVPNStatus.connected.action, .disconnect)
        XCTAssertEqual(NEVPNStatus.reasserting.action, .disconnect)
        XCTAssertNil(NEVPNStatus.disconnecting.action)
        XCTAssertEqual(NEVPNStatus.connected.menuTitle(for: "Home"), "Disconnect Home")
        XCTAssertEqual(NEVPNStatus.disconnected.menuTitle(for: "Office"), "Connect Office")
        XCTAssertEqual(NEVPNStatus.connecting.menuTitle(for: "Home"), "Cancel connection to Home")
        XCTAssertEqual(NEVPNStatus.disconnecting.menuTitle(for: "Home"), "Disconnecting Home…")
    }

    func testIconReflectsAllTunnelsRegardlessOfSelection() {
        XCTAssertEqual(TunnelIndicator(statuses: []), .inactive)
        XCTAssertEqual(TunnelIndicator(statuses: [.disconnected, .invalid]), .inactive)
        for status in [NEVPNStatus.connecting, .reasserting, .disconnecting] {
            XCTAssertEqual(TunnelIndicator(statuses: [.disconnected, status]), .changing)
            XCTAssertEqual(TunnelIndicator(statuses: [status, .connected]), .connected)
        }
        XCTAssertEqual(TunnelIndicator(statuses: [.connected, .disconnected]), .connected)
    }
}
