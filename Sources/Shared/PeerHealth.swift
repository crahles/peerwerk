import Foundation

/// All per-peer state stays inside the provider. The app receives one warning flag.
struct PeerHealth {
    static let request = Data("peer-health-v1".utf8)
    struct Attempt: Equatable {
        let key: String
        let refreshEndpoint: Bool
    }

    private struct Sample {
        var endpoint = false
        var received: UInt64?
        var handshake: UInt64?
    }

    private struct Watch {
        var received: UInt64
        var handshake: UInt64
        var nextCheck: ContinuousClock.Instant
        var probing = false
        var retries = 0
    }

    private var watches: [String: Watch] = [:]
    private var lastPoll: ContinuousClock.Instant?
    var unreachable: Bool { watches.values.contains { $0.retries > 0 } }

    mutating func check(_ runtime: String, now: ContinuousClock.Instant = .now,
                        date: Date = Date()) -> [Attempt] {
        // App quit, monitoring disabled, or Mac asleep. Require fresh evidence after a gap.
        if let lastPoll, now - lastPoll > .seconds(45) { watches.removeAll() }
        lastPoll = now
        let samples = Self.samples(runtime)
        var attempts: [Attempt] = []
        watches = watches.filter { samples[$0.key]?.endpoint == true }
        for (key, sample) in samples {
            guard sample.endpoint, let rx = sample.received, let handshake = sample.handshake else { continue }
            let age = max(0, date.timeIntervalSince1970 - Double(handshake))
            var watch = watches[key] ?? Watch(received: rx, handshake: handshake,
                                                nextCheck: now + .seconds(max(0, 150 - age)))
            if watch.received != rx || watch.handshake != handshake {
                watch = Watch(received: rx, handshake: handshake, nextCheck: now + .seconds(150))
            }
            if now >= watch.nextCheck {
                // An old handshake alone only warrants a probe. Allow WireGuard's
                // native retry cycle to run before declaring the peer unreachable.
                attempts.append(Attempt(key: key, refreshEndpoint: watch.probing))
                if watch.probing {
                    watch.retries = min(4, watch.retries + 1)
                    watch.nextCheck = now + .seconds(min(600, 60 << watch.retries))
                } else {
                    watch.probing = true
                    watch.nextCheck = now + .seconds(90)
                }
            }
            watches[key] = watch
        }
        return attempts
    }

    // WireGuard's runtime order can change between calls. Never match peers by index.
    private static func samples(_ runtime: String) -> [String: Sample] {
        var result: [String: Sample] = [:]
        var key: String?
        for line in runtime.split(separator: "\n") {
            let pair = line.split(separator: "=", maxSplits: 1)
            guard pair.count == 2 else { continue }
            if pair[0] == "public_key" {
                key = String(pair[1])
                continue
            }
            guard let key else { continue }
            switch pair[0] {
            case "endpoint": result[key, default: Sample()].endpoint = true
            case "rx_bytes": result[key, default: Sample()].received = UInt64(pair[1])
            case "last_handshake_time_sec": result[key, default: Sample()].handshake = UInt64(pair[1])
            default: break
            }
        }
        return result
    }
}
