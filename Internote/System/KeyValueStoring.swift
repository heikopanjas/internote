import Foundation

/// Stores property-list values by key. `UserDefaults` is the live store.
@MainActor
internal protocol KeyValueStoring: AnyObject {
    func object(forKey defaultName: String) -> Any?
    func set(_ value: Any?, forKey defaultName: String)
    func removeObject(forKey defaultName: String)
}
