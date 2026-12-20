import Foundation

@testable import Internote

/// An in-memory key-value store that records every write.
@MainActor
final class KeyValueStoreDouble: KeyValueStoring {
    private(set) var values: [String: Any] = [:]
    private(set) var writtenKeys: [String] = []

    init(values: [String: Any] = [:]) {
        self.values = values
    }

    func object(forKey defaultName: String) -> Any? {
        return self.values[defaultName]
    }

    func set(_ value: Any?, forKey defaultName: String) {
        self.writtenKeys.append(defaultName)
        self.values[defaultName] = value
    }

    func removeObject(forKey defaultName: String) {
        self.writtenKeys.append(defaultName)
        self.values[defaultName] = nil
    }
}
