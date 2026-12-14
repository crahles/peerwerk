import Foundation
import Security

enum Vault {
    private static func query(_ id: String) throws -> [CFString: Any] {
        guard UUID(uuidString: id) != nil else { throw ProfileError("The profile reference is invalid.") }
        guard let task = SecTaskCreateFromSelf(nil),
              let groups = SecTaskCopyValueForEntitlement(task, "keychain-access-groups" as CFString, nil) as? [String],
              let group = groups.first(where: { $0.hasSuffix(".profiles") }) else {
            throw ProfileError("The shared Keychain group is missing. Check the signing entitlements.")
        }
        return [
            kSecClass: kSecClassGenericPassword,
            kSecUseDataProtectionKeychain: true,
            kSecAttrAccessGroup: group,
            kSecAttrService: "Peerwerk profiles",
            kSecAttrAccount: id
        ]
    }

    static func store(_ text: String) throws -> String {
        let id = UUID().uuidString
        var item = try query(id)
        item[kSecValueData] = Data(text.utf8)
        item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        try check(SecItemAdd(item as CFDictionary, nil))
        return id
    }

    static func load(_ id: String) throws -> String {
        var item = try query(id)
        item[kSecReturnData] = true
        var value: CFTypeRef?
        try check(SecItemCopyMatching(item as CFDictionary, &value))
        guard let data = value as? Data, let text = String(data: data, encoding: .utf8) else {
            throw ProfileError("The saved profile could not be decoded.")
        }
        return text
    }

    static func delete(_ id: String) throws {
        let status = SecItemDelete(try query(id) as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }

    private static func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else {
            throw ProfileError("Keychain error \(status). Check device access and signing permissions.")
        }
    }
}
