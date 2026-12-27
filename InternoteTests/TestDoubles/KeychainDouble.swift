import Foundation
import Security
import Synchronization

@testable import Internote

/// A keychain in memory, by account.
final class KeychainDouble: Sendable {
    private let keys: Mutex<[String: Data]>
    /// What every operation answers instead, when set.
    let failure: OSStatus?

    init(_ keys: [ProviderID: String] = [:], failure: OSStatus? = nil) {
        self.keys = Mutex(Dictionary(uniqueKeysWithValues: keys.map { ($0.key.keychain.account, Data($0.value.utf8)) }))
        self.failure = failure
    }

    subscript(provider: ProviderID) -> String? {
        return self.keys.withLock { $0[provider.keychain.account] }.map { String(decoding: $0, as: UTF8.self) }
    }

    var api: SecItemAPI {
        return SecItemAPI(
            copyMatching: { query, result in
                let key = self.keys.withLock { $0[Self.account(of: query)] }
                result?.pointee = key as CFData?
                return self.failure ?? (key == nil ? errSecItemNotFound : errSecSuccess)
            },
            add: { item, _ in
                return self.failure ?? self.set(item, for: item)
            },
            update: { query, attributes in
                return self.failure ?? (self.keys.withLock { $0[Self.account(of: query)] } == nil ? errSecItemNotFound : self.set(attributes, for: query))
            },
            delete: { query in
                return self.failure ?? (self.keys.withLock { $0.removeValue(forKey: Self.account(of: query)) } == nil ? errSecItemNotFound : errSecSuccess)
            })
    }

    private func set(_ attributes: CFDictionary, for query: CFDictionary) -> OSStatus {
        let data = (attributes as NSDictionary)[kSecValueData as String] as? Data
        self.keys.withLock { $0[Self.account(of: query)] = data }
        return errSecSuccess
    }

    private static func account(of query: CFDictionary) -> String {
        return (query as NSDictionary)[kSecAttrAccount as String] as? String ?? ""
    }
}
