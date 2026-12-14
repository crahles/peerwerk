#if DIRECT_DISTRIBUTION || EDITOR_ONLY
import Foundation

/// A one-start handoff via NETunnelProviderSession. The saved VPN preferences
/// contain only the random reference. A stale start must not open another profile.
enum TunnelStart {
    static func options(reference: String, configuration: String) -> [String: NSObject] {
        ["reference": reference as NSString, "configuration": Data(configuration.utf8) as NSData]
    }

    static func configuration(_ options: [String: NSObject]?, reference: String) throws -> String {
        guard UUID(uuidString: reference) != nil,
              options?["reference"] as? String == reference,
              let bytes = options?["configuration"] as? Data,
              let text = String(data: bytes, encoding: .utf8), !text.isEmpty else {
            throw ProfileError("Start this tunnel from Peerwerk.")
        }
        return text
    }
}
#endif
