import Foundation
import Security

@testable import Internote

/// A fake keychain that records every query and answers with configured statuses.
final class SecItemFake: @unchecked Sendable {
    var copyStatus: OSStatus = errSecItemNotFound
    var copyResult: CFTypeRef?
    var updateStatus: OSStatus = errSecItemNotFound
    var addStatus: OSStatus = errSecSuccess
    var deleteStatus: OSStatus = errSecSuccess
    private(set) var copyQueries: [NSDictionary] = []
    private(set) var updateQueries: [NSDictionary] = []
    private(set) var updateAttributes: [NSDictionary] = []
    private(set) var addedItems: [NSDictionary] = []
    private(set) var deleteQueries: [NSDictionary] = []

    var api: SecItemAPI {
        return SecItemAPI(
            copyMatching: { query, result in
                self.copyQueries.append(query as NSDictionary)
                result?.pointee = self.copyResult
                return self.copyStatus
            },
            add: { item, _ in
                self.addedItems.append(item as NSDictionary)
                return self.addStatus
            },
            update: { query, attributes in
                self.updateQueries.append(query as NSDictionary)
                self.updateAttributes.append(attributes as NSDictionary)
                return self.updateStatus
            },
            delete: { query in
                self.deleteQueries.append(query as NSDictionary)
                return self.deleteStatus
            })
    }
}
