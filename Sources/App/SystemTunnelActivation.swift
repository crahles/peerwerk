#if DIRECT_DISTRIBUTION
import Foundation
import SystemExtensions

/// Only the direct-distribution app embeds a system extension. Submit on first
/// use so opening the library or editing a draft cannot trigger installation.
@MainActor
final class SystemTunnelActivation: NSObject, @preconcurrency OSSystemExtensionRequestDelegate {
    private var ready = false
    private var pending: CheckedContinuation<Void, Error>?
    private var approval: (() -> Void)?

    func activate(_ identifier: String, onApproval: @escaping () -> Void) async throws {
        if ready { return }
        guard pending == nil else { throw ProfileError("System extension activation is in progress.") }
        guard Bundle.main.bundleURL.deletingLastPathComponent().standardizedFileURL.path == "/Applications" else {
            throw ProfileError("Move Peerwerk to Applications and open it there to enable the VPN.")
        }
        try await withCheckedThrowingContinuation { continuation in
            pending = continuation
            approval = onApproval
            let request = OSSystemExtensionRequest.activationRequest(forExtensionWithIdentifier: identifier, queue: .main)
            request.delegate = self
            OSSystemExtensionManager.shared.submitRequest(request)
        }
    }

    func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) { approval?() }

    func request(_ request: OSSystemExtensionRequest, actionForReplacingExtension existing: OSSystemExtensionProperties,
                 withExtension replacement: OSSystemExtensionProperties) -> OSSystemExtensionRequest.ReplacementAction {
        existing.bundleVersion.compare(replacement.bundleVersion, options: .numeric) == .orderedDescending
            ? .cancel : .replace
    }

    func request(_ request: OSSystemExtensionRequest, didFinishWithResult result: OSSystemExtensionRequest.Result) {
        if result == .completed {
            ready = true
            finish(.success(()))
        } else {
            finish(.failure(ProfileError("Restart your Mac to finish installing the Peerwerk extension.")))
        }
    }

    func request(_ request: OSSystemExtensionRequest, didFailWithError error: Error) {
        finish(.failure(error))
    }

    private func finish(_ result: Result<Void, Error>) {
        let callback = pending
        pending = nil
        approval = nil
        callback?.resume(with: result)
    }
}
#endif
