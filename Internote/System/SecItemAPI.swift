import Security

/// The Security framework's keychain item functions, replaceable in tests.
internal struct SecItemAPI: Sendable {
    internal static let live = SecItemAPI(copyMatching: SecItemCopyMatching, add: SecItemAdd, update: SecItemUpdate, delete: SecItemDelete)

    internal let copyMatching: @Sendable (CFDictionary, UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus
    internal let add: @Sendable (CFDictionary, UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus
    internal let update: @Sendable (CFDictionary, CFDictionary) -> OSStatus
    internal let delete: @Sendable (CFDictionary) -> OSStatus
}
