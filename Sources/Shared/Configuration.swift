import Foundation

extension Profile {
    static let maxBytes = 256 * 1024

    static func parse(_ text: String, name: String, id: UUID = UUID()) throws -> Profile {
        guard text.utf8.count <= maxBytes, !text.utf8.contains(0) else {
            throw ProfileError("Choose a text configuration up to 256 KB.")
        }
        var profile = Profile(id: id, name: name)
        var inInterface = false
        var seen = Set<String>()
        for (lineNumber, raw) in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
            let line = String(raw.prefix { $0 != "#" }).trimmed
            if line.isEmpty { continue }
            switch line.lowercased() {
            case "[interface]" where !inInterface:
                inInterface = true
                continue
            case "[peer]" where inInterface:
                profile.peers.append(Peer())
                seen.removeAll()
                continue
            default: break
            }
            guard inInterface, let split = line.firstIndex(of: "=") else {
                throw ProfileError("Line \(lineNumber + 1) must be a section header or a setting inside a section.")
            }
            let field = String(line[..<split]).trimmed.lowercased()
            let value = String(line[line.index(after: split)...]).trimmed
            guard !value.isEmpty else { throw ProfileError("Line \(lineNumber + 1) has an empty value.") }
            let repeated = !seen.insert(field).inserted
            guard !repeated || ["address", "dns", "allowedips"].contains(field) else {
                throw ProfileError("Line \(lineNumber + 1) repeats a setting in the same section.")
            }
            let addition = (repeated ? ", " : "") + value
            let i = profile.peers.count - 1
            switch (i >= 0, field) {
            case (false, "privatekey"): profile.privateKey = value
            case (false, "address"): profile.address += addition
            case (false, "dns"): profile.dns += addition
            case (false, "listenport"): profile.listenPort = value
            case (false, "mtu"): profile.mtu = value
            case (true, "publickey"): profile.peers[i].publicKey = value
            case (true, "presharedkey"): profile.peers[i].presharedKey = value
            case (true, "endpoint"): profile.peers[i].endpoint = value
            case (true, "allowedips"): profile.peers[i].allowedIPs += addition
            case (true, "persistentkeepalive"): profile.peers[i].keepalive = value.lowercased() == "off" ? "0" : value
            default: throw ProfileError("Line \(lineNumber + 1) contains an unsupported setting. Shell commands and custom routing tables aren’t supported.")
            }
        }
        return try profile.validated()
    }

    func configuration() throws -> String {
        _ = try validated()
        var lines = ["[Interface]"]
        func add(_ field: String, _ value: String) throws {
            guard !value.isEmpty else { return }
            guard !value.contains(where: \.isNewline), !value.contains("#"), !value.utf8.contains(0) else {
                throw ProfileError("Use one line per field without comments.")
            }
            lines.append("\(field) = \(value)")
        }
        try add("PrivateKey", privateKey)
        try add("Address", address)
        try add("DNS", dns)
        try add("ListenPort", listenPort)
        try add("MTU", mtu)
        for peer in peers {
            lines += ["", "[Peer]"]
            try add("PublicKey", peer.publicKey)
            try add("PresharedKey", peer.presharedKey)
            try add("Endpoint", peer.endpoint)
            try add("AllowedIPs", peer.allowedIPs)
            try add("PersistentKeepalive", peer.keepalive)
        }
        let result = lines.joined(separator: "\n") + "\n"
        guard result.utf8.count <= Self.maxBytes else { throw ProfileError("The configuration exceeds 256 KB.") }
        return result
    }
}
