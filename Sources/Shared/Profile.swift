import CryptoKit
import Foundation
import Network

struct ProfileError: LocalizedError {
    let errorDescription: String?
    init(_ message: String.LocalizationValue) { errorDescription = AppLanguage.current.text(message) }
}

struct Peer: Identifiable {
    let id = UUID()
    var publicKey = ""
    var presharedKey = ""
    var endpoint = ""
    var allowedIPs = ""
    var keepalive = ""
}

struct Profile: Identifiable {
    var id = UUID()
    var name = ""
    var privateKey = ""
    var address = ""
    var dns = ""
    var listenPort = ""
    var mtu = ""
    var peers: [Peer] = []

    static func new() -> Profile {
        var bytes = Curve25519.KeyAgreement.PrivateKey().rawRepresentation
        bytes[0] &= 248
        bytes[31] = (bytes[31] & 127) | 64
        return Profile(privateKey: bytes.base64EncodedString(), peers: [Peer()])
    }

    var publicKey: String? {
        guard let data = Self.keyData(privateKey),
              let key = try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: data) else { return nil }
        return key.publicKey.rawRepresentation.base64EncodedString()
    }

    private static func keyData(_ text: String) -> Data? {
        guard let data = Data(base64Encoded: text), data.count == 32,
              data.contains(where: { $0 != 0 }), data.base64EncodedString() == text else { return nil }
        return data
    }

    func validated() throws -> Self {
        guard !name.trimmed.isEmpty, name.count <= 64,
              name.rangeOfCharacter(from: .controlCharacters) == nil,
              !name.contains("/"), !name.contains(":") else {
            throw ProfileError("Use a tunnel name of up to 64 characters without slashes or colons.")
        }
        guard let publicKey else { throw ProfileError("Enter a valid WireGuard private key.") }
        guard !address.isEmpty, address.items.allSatisfy(Self.isNetwork) else {
            throw ProfileError("Enter an interface address such as 10.0.0.2/32.")
        }
        if !dns.isEmpty && !dns.items.allSatisfy({ Self.isIP($0) || Self.isDomain($0) }) {
            throw ProfileError("Check the DNS server addresses and search domains.")
        }
        guard listenPort.isEmpty || UInt16(listenPort) != nil else {
            throw ProfileError("The listen port must be between 0 and 65535.")
        }
        guard mtu.isEmpty || (UInt16(mtu) ?? 0) >= 576 else {
            throw ProfileError("Use an MTU between 576 and 65535 or leave it blank.")
        }
        guard !peers.isEmpty else { throw ProfileError("Add at least one peer.") }
        var keys = Set<String>()
        for (index, peer) in peers.enumerated() {
            guard Self.keyData(peer.publicKey) != nil, peer.publicKey != publicKey,
                  keys.insert(peer.publicKey).inserted else {
                throw ProfileError("Peer \(index + 1) needs a valid, unique public key different from this interface’s key.")
            }
            guard peer.presharedKey.isEmpty || Self.keyData(peer.presharedKey) != nil else {
                throw ProfileError("Peer \(index + 1) has an invalid preshared key.")
            }
            guard peer.endpoint.isEmpty || Self.isEndpoint(peer.endpoint) else {
                throw ProfileError("Peer \(index + 1) needs a host and port such as 192.0.2.1:51820 or [::1]:51820.")
            }
            guard !peer.allowedIPs.isEmpty, peer.allowedIPs.items.allSatisfy(Self.isNetwork) else {
                throw ProfileError("Check the allowed IPs for peer \(index + 1). Use addresses or CIDR ranges.")
            }
            guard peer.keepalive.isEmpty || UInt16(peer.keepalive) != nil else {
                throw ProfileError("Peer \(index + 1) needs a keepalive interval from 0 to 65535 seconds.")
            }
        }
        return self
    }

    static func isIP(_ value: String) -> Bool {
        IPv4Address(value) != nil || IPv6Address(value) != nil
    }

    private static func isNetwork(_ value: String) -> Bool {
        let parts = value.components(separatedBy: "/")
        guard parts.count <= 2, isIP(parts[0]), !value.contains("%") else { return false }
        if parts.count == 1 { return true }
        guard let prefix = UInt8(parts[1]) else { return false }
        return prefix <= (IPv4Address(parts[0]) == nil ? 128 : 32)
    }

    private static func isDomain(_ value: String) -> Bool {
        let host = value.hasSuffix(".") ? String(value.dropLast()) : value
        return host.count <= 253 && host.contains(where: { $0.isLetter }) &&
            host.components(separatedBy: ".").allSatisfy { label in
                (1...63).contains(label.count) && !label.hasPrefix("-") && !label.hasSuffix("-") &&
                    label.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
            }
    }

    private static func isEndpoint(_ value: String) -> Bool {
        guard let colon = value.lastIndex(of: ":"), let port = UInt16(value[value.index(after: colon)...]),
              port > 0 else { return false }
        let host = String(value[..<colon])
        if host.hasPrefix("[") && host.hasSuffix("]") {
            return !host.contains("%") && IPv6Address(String(host.dropFirst().dropLast())) != nil
        }
        return IPv4Address(host) != nil || isDomain(host)
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var items: [String] { components(separatedBy: ",").map(\.trimmed) }
}
