import Foundation
import Security
import Testing

@testable import Internote

struct KeychainStoreTests {
    let fake = SecItemFake()

    var store: KeychainStore {
        return KeychainStore(api: self.fake.api, configuration: .claudeAPIKey)
    }

    @Test func queriesNameTheInternoteItemInTheDataProtectionKeychain() throws {
        _ = try self.store.readKey()
        let query = try #require(self.fake.copyQueries.first)
        #expect(query[kSecClass as String] as? String == kSecClassGenericPassword as String)
        #expect(query[kSecAttrService as String] as? String == "com.panjas.internote")
        #expect(query[kSecAttrAccount as String] as? String == "claude-api-key")
        #expect(query[kSecAttrAccessGroup as String] as? String == "8J2G689FCZ.com.panjas.internote")
        #expect(query[kSecUseDataProtectionKeychain as String] as? Bool == true)
        // iCloud syncs it.
        #expect(query[kSecAttrSynchronizable as String] as? Bool == true)
        #expect(query[kSecReturnData as String] as? Bool == true)
    }

    @Test func readReturnsTheStoredKey() throws {
        self.fake.copyStatus = errSecSuccess
        self.fake.copyResult = Data("sk-ant-api03-key".utf8) as CFData
        #expect(try self.store.readKey() == "sk-ant-api03-key")
    }

    @Test func readReturnsNilWithoutItem() throws {
        #expect(try self.store.readKey() == nil)
    }

    @Test func readFailsForAnItemThatIsNotData() {
        self.fake.copyStatus = errSecSuccess
        self.fake.copyResult = "not data" as CFString
        #expect(throws: KeychainError.unreadableItem) {
            try self.store.readKey()
        }
    }

    @Test func readFailsForAnItemThatIsNotUTF8() {
        self.fake.copyStatus = errSecSuccess
        self.fake.copyResult = Data([0xFF, 0xFE]) as CFData
        #expect(throws: KeychainError.unreadableItem) {
            try self.store.readKey()
        }
    }

    @Test(arguments: [
        (errSecMissingEntitlement, KeychainError.missingEntitlement),
        (errSecInteractionNotAllowed, .unexpectedStatus(errSecInteractionNotAllowed))
    ])
    func readMapsFailures(status: OSStatus, error: KeychainError) {
        self.fake.copyStatus = status
        #expect(throws: error) {
            try self.store.readKey()
        }
    }

    @Test func saveUpdatesAnExistingItem() throws {
        self.fake.updateStatus = errSecSuccess
        try self.store.saveKey("sk-ant-api03-new")
        let attributes = try #require(self.fake.updateAttributes.first)
        #expect(attributes[kSecValueData as String] as? Data == Data("sk-ant-api03-new".utf8))
        #expect(attributes[kSecAttrLabel as String] as? String == "Internote Claude API Key")
        #expect(attributes[kSecAttrAccessible as String] as? String == kSecAttrAccessibleWhenUnlocked as String)
        #expect(self.fake.addedItems.isEmpty == true)
    }

    @Test func saveAddsTheItemWhenNoneExists() throws {
        try self.store.saveKey("sk-ant-api03-new")
        let item = try #require(self.fake.addedItems.first)
        #expect(item[kSecAttrService as String] as? String == "com.panjas.internote")
        #expect(item[kSecValueData as String] as? Data == Data("sk-ant-api03-new".utf8))
        #expect(item[kSecAttrLabel as String] as? String == "Internote Claude API Key")
    }

    @Test func everyChangeIsToTheSyncedItem() throws {
        try self.store.saveKey("sk-ant-api03-new")
        try self.store.removeKey()
        #expect(self.fake.updateQueries.first?[kSecAttrSynchronizable as String] as? Bool == true)
        #expect(self.fake.addedItems.first?[kSecAttrSynchronizable as String] as? Bool == true)
        #expect(self.fake.deleteQueries.first?[kSecAttrSynchronizable as String] as? Bool == true)
        // An item that is only readable on this device can't be synced.
        #expect(self.fake.addedItems.first?[kSecAttrAccessible as String] as? String == kSecAttrAccessibleWhenUnlocked as String)
    }

    /// Naming the system's functions doesn't call them.
    @Test func theLiveKeychainCanBeNamed() {
        #expect(KeychainStore(api: .live, configuration: .openAIAPIKey).configuration == .openAIAPIKey)
    }

    @Test func eachProviderHasAnItemOfItsOwn() {
        #expect(KeychainConfiguration.claudeAPIKey.account != KeychainConfiguration.openAIAPIKey.account)
        #expect(KeychainConfiguration.openAIAPIKey.label == "Internote OpenAI API Key")
    }

    @Test func saveFailsWhenTheUpdateFails() {
        self.fake.updateStatus = errSecMissingEntitlement
        #expect(throws: KeychainError.missingEntitlement) {
            try self.store.saveKey("key")
        }
        #expect(self.fake.addedItems.isEmpty == true)
    }

    @Test func saveFailsWhenTheAddFails() {
        self.fake.addStatus = errSecDuplicateItem
        #expect(throws: KeychainError.unexpectedStatus(errSecDuplicateItem)) {
            try self.store.saveKey("key")
        }
    }

    @Test(arguments: [errSecSuccess, errSecItemNotFound])
    func removeSucceedsWithOrWithoutItem(status: OSStatus) throws {
        self.fake.deleteStatus = status
        try self.store.removeKey()
        let query = try #require(self.fake.deleteQueries.first)
        #expect(query[kSecAttrAccount as String] as? String == "claude-api-key")
    }

    @Test func removeFailsForOtherStatuses() {
        self.fake.deleteStatus = errSecMissingEntitlement
        #expect(throws: KeychainError.missingEntitlement) {
            try self.store.removeKey()
        }
    }
}
