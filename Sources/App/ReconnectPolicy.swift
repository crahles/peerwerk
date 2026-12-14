import NetworkExtension

/// Only previously established connections are eligible. Nothing here survives app termination.
struct ReconnectPolicy {
    private static let delays = [3, 10, 30, 60, 120]
    private struct Session {
        var attempts = 0
        var connectedSince: ContinuousClock.Instant?
    }
    private var sessions: [UUID: Session] = [:]
    private(set) var pending: UUID?

    mutating func stop(_ id: UUID) {
        sessions[id] = nil
        if pending == id { pending = nil }
    }

    mutating func observe(_ statuses: [UUID: NEVPNStatus], eligible: Set<UUID>,
                          now: ContinuousClock.Instant = .now) {
        for id in sessions.keys where !eligible.contains(id) || statuses[id] == .invalid || statuses[id] == nil {
            stop(id)
        }
        if let pending, statuses.values.contains(where: { !$0.isIdle }) { stop(pending) }
        for (id, status) in statuses where eligible.contains(id) && (status == .connected || status == .reasserting) {
            if sessions[id]?.connectedSince == nil {
                sessions[id, default: Session()].connectedSince = now
            }
        }
    }

    mutating func schedule(_ id: UUID, after error: Error?, now: ContinuousClock.Instant = .now) -> Duration? {
        guard var session = sessions[id], pending == nil, let error, Self.isRetryable(error) else {
            stop(id)
            return nil
        }
        // Briefly reconnecting between failures must not create an endless loop.
        if let since = session.connectedSince, now - since >= .seconds(60) { session.attempts = 0 }
        guard session.attempts < Self.delays.count else {
            stop(id)
            return nil
        }
        let delay = Self.delays[session.attempts]
        session.attempts += 1
        session.connectedSince = nil
        sessions[id] = session
        pending = id
        return .seconds(delay)
    }

    mutating func takePending(_ id: UUID) -> Bool {
        guard pending == id else { return false }
        pending = nil
        return true
    }

    private static func isRetryable(_ error: Error) -> Bool {
        let error = error as NSError
        if error.domain == NEVPNErrorDomain { return error.code == NEVPNError.connectionFailed.rawValue }
        if error.domain == NSURLErrorDomain { return error.code != NSURLErrorCancelled }
        // WireGuardKit can report its own errors, including DNS failures during a retry.
        if error.domain == "WireGuardKit.WireGuardAdapterError" { return true }
        guard error.domain == NEVPNConnectionErrorDomain else { return false }
        switch NEVPNConnectionError(rawValue: error.code) {
        case .overslept, .noNetworkAvailable, .unrecoverableNetworkChange, .serverAddressResolutionFailed,
             .serverNotResponding, .serverDead, .pluginFailed, .negotiationFailed, .serverDisconnected:
            return true
        default:
            return false
        }
    }
}
