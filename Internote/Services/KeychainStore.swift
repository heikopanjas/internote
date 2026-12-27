import Foundation
import Security

/// Reads, saves, and removes a provider's API key in the data protection keychain. The user's other Macs get it through iCloud, when
/// iCloud syncs passwords; without that it stays on this Mac.
internal struct KeychainStore: Sendable {
    internal let api: SecItemAPI
    internal let configuration: KeychainConfiguration

    /// Returns the stored key, or `nil` when there is none.
    internal func readKey() throws(KeychainError) -> String? {
        var query = self.itemQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = self.api.copyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw Self.error(for: status)
        }
        guard let data = result as? Data, let key = String(data: data, encoding: .utf8) else {
            throw KeychainError.unreadableItem
        }
        return key
    }

    /// Replaces the stored key, or adds it when there is none.
    internal func saveKey(_ key: String) throws(KeychainError) -> Void {
        let attributes: [String: Any] = [
            kSecValueData as String: Data(key.utf8),
            kSecAttrLabel as String: self.configuration.label,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlocked
        ]
        let updateStatus = self.api.update(self.itemQuery() as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }
        guard updateStatus == errSecItemNotFound else {
            throw Self.error(for: updateStatus)
        }
        var item = self.itemQuery()
        for (attribute, value) in attributes {
            item[attribute] = value
        }
        let addStatus = self.api.add(item as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw Self.error(for: addStatus)
        }
    }

    /// Removes the stored key. Removing a key that does not exist succeeds.
    internal func removeKey() throws(KeychainError) -> Void {
        let status = self.api.delete(self.itemQuery() as CFDictionary)
        if status == errSecSuccess {
            return
        }
        guard status == errSecItemNotFound else {
            throw Self.error(for: status)
        }
    }

    private func itemQuery() -> [String: Any] {
        return [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: KeychainConfiguration.service,
            kSecAttrAccount as String: self.configuration.account,
            kSecAttrAccessGroup as String: KeychainConfiguration.accessGroup,
            kSecAttrSynchronizable as String: true,
            kSecUseDataProtectionKeychain as String: true
        ]
    }

    private static func error(for status: OSStatus) -> KeychainError {
        if status == errSecMissingEntitlement {
            return .missingEntitlement
        }
        return .unexpectedStatus(status)
    }
}
