import Security

/// Why a keychain operation failed. It carries the status code only, never the key.
internal enum KeychainError: Error, Equatable, Sendable {
    /// The build is not signed with the keychain access group entitlement.
    case missingEntitlement
    /// The stored item could not be read as a UTF-8 key.
    case unreadableItem
    case unexpectedStatus(OSStatus)
}
