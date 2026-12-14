import Foundation
import NetworkExtension
import WireGuardKit

final class PacketTunnelProvider: NEPacketTunnelProvider {
    private lazy var adapter = WireGuardAdapter(with: self) { _, _ in }
    // Access only from the adapter's serial work queue.
    private var health = PeerHealth()

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        do {
            guard let proto = protocolConfiguration as? NETunnelProviderProtocol,
                  let reference = proto.providerConfiguration?["reference"] as? String else {
                throw ProfileError("Missing tunnel reference.")
            }
            #if DIRECT_DISTRIBUTION
            let configuration = try TunnelStart.configuration(options, reference: reference)
            #else
            let configuration = try Vault.load(reference)
            #endif
            let profile = try Profile.parse(configuration, name: "Peerwerk")
            adapter.start(tunnelConfiguration: try profile.tunnel()) { error in
                self.health = PeerHealth()
                completionHandler(error)
            }
        } catch {
            completionHandler(error)
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        adapter.stop { _ in completionHandler() }
    }

    override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)? = nil) {
        guard messageData == Traffic.request || messageData == PeerHealth.request else {
            completionHandler?(nil)
            return
        }
        adapter.getRuntimeConfiguration { runtime in
            guard let runtime else { completionHandler?(nil); return }
            if messageData == PeerHealth.request {
                for attempt in self.health.check(runtime) {
                    self.adapter.requestHandshake(for: attempt.key, refreshEndpoint: attempt.refreshEndpoint)
                }
                completionHandler?(Data([self.health.unreachable ? 1 : 0]))
            } else {
                completionHandler?(try? JSONEncoder().encode(Traffic(runtime: runtime)))
            }
        }
    }
}

private extension Profile {
    func tunnel() throws -> TunnelConfiguration {
        let invalid = ProfileError("WireGuard could not decode the saved configuration.")
        func ranges(_ list: String) throws -> [IPAddressRange] {
            try list.items.map {
                guard let range = IPAddressRange(from: $0) else { throw invalid }
                return range
            }
        }
        guard let key = PrivateKey(base64Key: privateKey) else { throw invalid }
        var config = InterfaceConfiguration(privateKey: key)
        config.addresses = try ranges(address)
        config.listenPort = UInt16(listenPort)
        config.mtu = UInt16(mtu)
        for value in dns.items where !value.isEmpty {
            if let server = DNSServer(from: value) { config.dns.append(server) }
            else { config.dnsSearch.append(value) }
        }
        let configs = try peers.map { peer in
            guard let key = PublicKey(base64Key: peer.publicKey) else { throw invalid }
            var result = PeerConfiguration(publicKey: key)
            if !peer.presharedKey.isEmpty {
                guard let secret = PreSharedKey(base64Key: peer.presharedKey) else { throw invalid }
                result.preSharedKey = secret
            }
            if !peer.endpoint.isEmpty {
                guard let endpoint = Endpoint(from: peer.endpoint) else { throw invalid }
                result.endpoint = endpoint
            }
            result.allowedIPs = try ranges(peer.allowedIPs)
            result.persistentKeepAlive = UInt16(peer.keepalive)
            return result
        }
        return TunnelConfiguration(name: name, interface: config, peers: configs)
    }
}
