import AppKit
import ServiceManagement
import XCTest
@testable import Peerwerk

private final class TestLoginItem: LoginItem {
    var status: SMAppService.Status = .notRegistered
    var needsApproval = false
    var fails = false
    var registrations = 0

    func register() throws {
        registrations += 1
        if fails { throw CocoaError(.fileWriteNoPermission) }
        status = needsApproval ? .requiresApproval : .enabled
    }

    func unregister() throws {
        if fails { throw CocoaError(.fileWriteNoPermission) }
        status = .notRegistered
    }
}

final class AppPreferencesTests: XCTestCase {
    @MainActor
    func testLoginIsOptInAndTracksSystemChanges() {
        let item = TestLoginItem()
        let settings = AppPreferences(loginItem: item)
        XCTAssertEqual(item.registrations, 0)
        settings.setLaunchAtLogin(true)
        XCTAssertEqual(settings.loginStatus, .enabled)
        settings.setLaunchAtLogin(true)
        XCTAssertEqual(item.registrations, 1)
        item.status = .requiresApproval
        settings.refreshLoginStatus()
        XCTAssertEqual(settings.loginStatus, .requiresApproval)
        settings.setLaunchAtLogin(false)
        XCTAssertEqual(item.status, .notRegistered)
        item.needsApproval = true
        settings.setLaunchAtLogin(true)
        XCTAssertEqual(settings.loginStatus, .requiresApproval)
    }

    @MainActor
    func testRegistrationFailureKeepsActualState() {
        let item = TestLoginItem()
        let settings = AppPreferences(loginItem: item)
        item.fails = true
        settings.setLaunchAtLogin(true)
        XCTAssertEqual(settings.loginStatus, .notRegistered)
        XCTAssertNotNil(settings.problem)
        settings.problem = nil
        item.status = .enabled
        settings.setLaunchAtLogin(false)
        XCTAssertEqual(settings.loginStatus, .enabled)
        XCTAssertNotNil(settings.problem)
    }

    @MainActor
    func testDockPreferenceIsIndependentAndSurvivesRelaunch() throws {
        let suite = "PeerwerkTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let item = TestLoginItem()
        var policies: [NSApplication.ActivationPolicy] = []
        func makePreferences() -> AppPreferences {
            AppPreferences(loginItem: item, defaults: defaults) { policies.append($0); return true }
        }
        let first = makePreferences()
        XCTAssertFalse(first.dockHidden)
        first.restoreDockPolicy()
        XCTAssertTrue(policies.isEmpty)
        first.setDockHidden(true)
        let second = makePreferences()
        second.restoreDockPolicy()
        XCTAssertTrue(second.dockHidden)
        second.setDockHidden(false)
        XCTAssertFalse(makePreferences().dockHidden)
        XCTAssertEqual(policies, [.accessory, .accessory, .regular])
        XCTAssertEqual(item.registrations, 0)
        let failing = AppPreferences(loginItem: item, defaults: defaults) { _ in false }
        failing.setDockHidden(true)
        XCTAssertNotNil(failing.problem)
        XCTAssertFalse(makePreferences().dockHidden)
    }

    @MainActor
    func testBackgroundLaunchOnlyForLoginEvents() {
        XCTAssertFalse(PeerwerkDelegate.isLoginLaunch(nil))
        let event = NSAppleEventDescriptor(eventClass: kCoreEventClass, eventID: kAEOpenApplication,
                                           targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID),
                                           transactionID: AETransactionID(kAnyTransactionID))
        XCTAssertFalse(PeerwerkDelegate.isLoginLaunch(event))
        event.setParam(NSAppleEventDescriptor(enumCode: keyAELaunchedAsLogInItem), forKeyword: keyAEPropData)
        XCTAssertTrue(PeerwerkDelegate.isLoginLaunch(event))
    }
}
