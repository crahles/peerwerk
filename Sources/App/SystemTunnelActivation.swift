#if DIRECT_DISTRIBUTION || EDITOR_ONLY
import Combine
import Foundation
import SystemExtensions

/// Only the direct-distribution app submits requests. The editor tests use a
/// local submit closure to exercise delegate callbacks without installing a VPN.
@MainActor
final class SystemTunnelActivation: NSObject, ObservableObject, @preconcurrency OSSystemExtensionRequestDelegate {
    enum Phase { case idle, activating, needsApproval }
    @Published private(set) var phase: Phase = .idle

    private var ready = false
    private var current: OSSystemExtensionRequest?
    private var pending: CheckedContinuation<Void, Error>?
    private var timer: Task<Void, Never>?
    private let timeout: Duration
    private let submit: (OSSystemExtensionRequest) -> Void

    init(timeout: Duration = .seconds(120), submit: @escaping (OSSystemExtensionRequest) -> Void) {
        self.timeout = timeout
        self.submit = submit
    }

    func activate(_ identifier: String) async throws {
        try Task.checkCancellation()
        if ready { return }
        guard current == nil else { throw ProfileError("System extension activation is in progress.") }
        #if DIRECT_DISTRIBUTION
        guard Bundle.main.bundleURL.deletingLastPathComponent().standardizedFileURL.path == "/Applications" else {
            throw ProfileError("Move Peerwerk to Applications and open it there to enable the VPN.")
        }
        #endif

        let request = OSSystemExtensionRequest.activationRequest(forExtensionWithIdentifier: identifier, queue: .main)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                current = request
                pending = continuation
                phase = .activating
                request.delegate = self
                timer = Task { [weak self, timeout] in
                    do { try await Task.sleep(for: timeout) } catch { return }
                    self?.finish(request, .failure(ProfileError("Activation timed out. Check the Peerwerk network extension in System Settings and try again.")))
                }
                submit(request)
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.finish(request, .failure(CancellationError())) }
        }
        try Task.checkCancellation()
    }

    /// Stop the app operation only. macOS can still approve its own request.
    func stopWaiting() {
        guard let current else { return }
        finish(current, .failure(CancellationError()))
    }

    func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
        guard request === current else { return }
        phase = .needsApproval
    }

    func request(_ request: OSSystemExtensionRequest, actionForReplacingExtension existing: OSSystemExtensionProperties,
                 withExtension replacement: OSSystemExtensionProperties) -> OSSystemExtensionRequest.ReplacementAction {
        guard request === current else { return .cancel }
        return existing.bundleVersion.compare(replacement.bundleVersion, options: .numeric) == .orderedDescending
            ? .cancel : .replace
    }

    func request(_ request: OSSystemExtensionRequest, didFinishWithResult result: OSSystemExtensionRequest.Result) {
        if result == .completed {
            finish(request, .success(()))
        } else {
            finish(request, .failure(ProfileError("Restart your Mac to finish installing the Peerwerk extension.")))
        }
    }

    func request(_ request: OSSystemExtensionRequest, didFailWithError error: Error) {
        finish(request, .failure(error))
    }

    private func finish(_ request: OSSystemExtensionRequest, _ result: Result<Void, Error>) {
        // A late approval for an abandoned save must never resume a later save.
        guard request === current, let callback = pending else { return }
        if case .success = result { ready = true }
        timer?.cancel()
        timer = nil
        current = nil
        pending = nil
        phase = .idle
        callback.resume(with: result)
    }
}
#endif
