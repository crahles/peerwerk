import SystemExtensions
import XCTest
@testable import Peerwerk

@MainActor
final class SystemTunnelActivationTests: XCTestCase {
    private let identifier = "com.example.Peerwerk.SystemTunnel"

    private func waitForRequest(_ request: @autoclosure () -> OSSystemExtensionRequest?) async throws -> OSSystemExtensionRequest {
        let deadline = ContinuousClock.now + .seconds(1)
        while request() == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(1))
        }
        return try XCTUnwrap(request())
    }

    func testStopAndRetryIgnoresLateApproval() async throws {
        var requests: [OSSystemExtensionRequest] = []
        let activation = SystemTunnelActivation(timeout: .seconds(3)) { requests.append($0) }
        let first = Task { try await activation.activate(identifier) }
        let old = try await waitForRequest(requests.first)
        XCTAssertEqual(activation.phase, .activating)
        activation.requestNeedsUserApproval(old)
        XCTAssertEqual(activation.phase, .needsApproval)
        do {
            try await activation.activate(identifier)
            XCTFail("Overlapping requests must be rejected")
        } catch is ProfileError {}
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(activation.phase, .needsApproval)
        activation.stopWaiting()
        activation.stopWaiting()
        do {
            try await first.value
            XCTFail("The abandoned save must not continue")
        } catch is CancellationError {}
        XCTAssertEqual(activation.phase, .idle)

        let retry = Task { try await activation.activate(identifier) }
        let current = try await waitForRequest(requests.dropFirst().first)
        XCTAssertFalse(old === current)
        activation.requestNeedsUserApproval(old)
        activation.request(old, didFinishWithResult: .completed)
        XCTAssertEqual(activation.phase, .activating)
        activation.requestNeedsUserApproval(current)
        activation.request(old, didFailWithError: CancellationError())
        XCTAssertEqual(activation.phase, .needsApproval)
        activation.request(current, didFinishWithResult: .completed)
        try await retry.value
        XCTAssertEqual(activation.phase, .idle)
        try await activation.activate(identifier)
        XCTAssertEqual(requests.count, 2)
    }

    func testTimeoutAndDenialAllowRetry() async throws {
        var requests: [OSSystemExtensionRequest] = []
        let activation = SystemTunnelActivation(timeout: .milliseconds(50)) { requests.append($0) }
        do {
            try await activation.activate(identifier)
            XCTFail("Missing callbacks must time out")
        } catch is ProfileError {}
        XCTAssertEqual(activation.phase, .idle)
        let old = try XCTUnwrap(requests.first)
        activation.request(old, didFinishWithResult: .completed)
        let retry = Task { try await activation.activate(identifier) }
        let current = try await waitForRequest(requests.dropFirst().first)
        activation.request(current, didFailWithError: CocoaError(.userCancelled))
        do {
            try await retry.value
            XCTFail("Denied activation must fail")
        } catch let error as CocoaError {
            XCTAssertEqual(error.code, .userCancelled)
        }
        XCTAssertEqual(activation.phase, .idle)
    }

    func testTaskCancellationWhileAwaitingApproval() async throws {
        var request: OSSystemExtensionRequest?
        let activation = SystemTunnelActivation(timeout: .seconds(3)) { request = $0 }
        let task = Task { try await activation.activate(identifier) }
        let pending = try await waitForRequest(request)
        activation.requestNeedsUserApproval(pending)
        task.cancel()
        do {
            try await task.value
            XCTFail("Cancelled operation must not continue")
        } catch is CancellationError {}
        XCTAssertEqual(activation.phase, .idle)
    }
}
