import XCTest
@testable import Peerwerk

final class ProfileTests: XCTestCase {
    let local = Profile.new()
    let peer = Profile.new()
    var sample: String {
        """
        # test only
        [Interface]
        PrivateKey = \(local.privateKey)
        Address = 10.1.0.2/32 # local
        Address = fd00::2/128
        ListenPort = 1234
        DNS = 10.1.0.1, corp.example
        MTU = 1420

        [Peer]
        PublicKey = \(peer.publicKey!)
        Endpoint = [2001:db8::1]:51820
        AllowedIPs = 0.0.0.0/0
        AllowedIPs = ::/0
        PersistentKeepalive = 25
        """
    }

    func testRoundTrip() throws {
        let config = sample + "\n[Peer]\nPublicKey = \(Profile.new().publicKey!)\nAllowedIPs = 10.2.0.1\nPresharedKey = \(peer.privateKey)"
        let first = try Profile.parse(config.replacingOccurrences(of: "\n", with: "\r\n"), name: "Test")
        XCTAssertEqual(first.address, "10.1.0.2/32, fd00::2/128")
        XCTAssertEqual(first.peers.first?.allowedIPs, "0.0.0.0/0, ::/0")
        XCTAssertEqual(first.peers.count, 2)
        XCTAssertEqual(first.publicKey, local.publicKey)
        let exported = try first.configuration()
        XCTAssertEqual(try Profile.parse(exported, name: "Test").configuration(), exported)
    }

    func testInvalidInput() {
        for input in [
            sample + "\nPostUp = secret", sample + "\nEndpoint = x:25",
            sample + "\n[Peer]\nPublicKey = \(peer.publicKey!)\nAllowedIPs = ::/0",
            sample + "\n[Interface]", sample + "\nAllowedIPs = 1.2.3.4/33",
            sample.replacingOccurrences(of: "128", with: "129"),
            sample.replacingOccurrences(of: "51820", with: "65536"),
            sample.replacingOccurrences(of: "[2001:db8::1]", with: "bad host"),
            sample.replacingOccurrences(of: local.privateKey, with: "secret"),
            sample.replacingOccurrences(of: peer.publicKey!, with: local.publicKey!),
            sample.replacingOccurrences(of: "10.1.0.1", with: "999.1.1.1"),
            sample + "\nAllowedIPs = ::/0,",
            sample + "\u{0}", sample + String(repeating: " ", count: Profile.maxBytes)
        ] {
            XCTAssertThrowsError(try Profile.parse(input, name: "Test")) { error in
                XCTAssertFalse(error.localizedDescription.contains("secret"))
                XCTAssertFalse(error.localizedDescription.contains(self.local.privateKey))
            }
        }
    }

    func testEditorCannotInjectCommands() throws {
        var profile = try Profile.parse(sample, name: "Test")
        profile.address = "10.1.0.1/32\nPostUp = echo"
        XCTAssertThrowsError(try profile.configuration())
    }

    func testTrafficRedaction() throws {
        let traffic = Traffic(runtime: "private_key=secret\nrx_bytes=35\ntx_bytes=7\nlast_handshake_time_sec=30\nrx_bytes=12\nlast_handshake_time_sec=20\n")
        XCTAssertEqual(traffic.received, 47)
        XCTAssertEqual(traffic.sent, 7)
        XCTAssertEqual(traffic.handshake, Date(timeIntervalSince1970: 30))
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(traffic), as: UTF8.self).contains("secret"))
        XCTAssertNil(Traffic(runtime: "last_handshake_time_sec=0").handshake)
    }
}

extension ProfileTests {
    func testOwnerOnlyExportAndReplacement() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("test.conf")
        var profile = try Profile.parse(sample, name: "Test")
        for port in ["51234", "51235"] {
            profile.listenPort = port
            try profile.writeConfiguration(to: file)
            let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
            XCTAssertEqual(mode, 0o600)
            let text = try String(contentsOf: file, encoding: .utf8)
            XCTAssertEqual(try Profile.parse(text, name: "Test").listenPort, port)
            try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        }
    }

    @MainActor
    func testEditorLifecycle() async throws {
        let store = TunnelStore()
        var profile = try Profile.parse(sample, name: "Home")
        try await store.save(profile)
        XCTAssertEqual(store.selection, profile.id)
        do {
            try await store.save(Profile.parse(sample, name: "HOME"))
            XCTFail("Accepted duplicate name")
        } catch is ProfileError {}
        profile.name = "Office"
        try await store.save(profile)
        XCTAssertEqual(store.profiles.map(\.name), ["Office"])
        await store.remove(profile.id)
        XCTAssertNil(store.selected)
        XCTAssertTrue(store.profiles.isEmpty)
    }
}
