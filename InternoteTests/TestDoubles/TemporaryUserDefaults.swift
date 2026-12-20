import Foundation

/// A private `UserDefaults` suite that is removed again when the value is released.
final class TemporaryUserDefaults {
    let suiteName = "com.panjas.internote.tests.\(UUID().uuidString)"
    let defaults: UserDefaults

    init() {
        guard let defaults = UserDefaults(suiteName: self.suiteName) else {
            preconditionFailure("UserDefaults rejected the suite name \(self.suiteName)")
        }
        self.defaults = defaults
    }

    deinit {
        self.defaults.removePersistentDomain(forName: self.suiteName)
    }
}
