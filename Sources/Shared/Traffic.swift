import Foundation

struct Traffic: Codable, Equatable {
    static let request = Data("traffic-v1".utf8)
    var received: UInt64 = 0
    var sent: UInt64 = 0
    var handshake: Date?

    // Only aggregated counters and the most recent handshake may leave the extension.
    init(runtime: String) {
        for line in runtime.split(separator: "\n") {
            let pair = line.split(separator: "=", maxSplits: 1)
            guard pair.count == 2, let value = UInt64(pair[1]) else { continue }
            switch pair[0] {
            case "rx_bytes": received &+= value
            case "tx_bytes": sent &+= value
            case "last_handshake_time_sec" where value > 0:
                let date = Date(timeIntervalSince1970: Double(value))
                handshake = max(handshake ?? date, date)
            default: break
            }
        }
    }
}
