import Foundation

/// A private `UserDefaults` suite that is removed again when the value is released.
///
/// The suite's name is a path in a temporary folder, so its file is there. With an ordinary name it would be in `~/Library/Preferences`, where the
/// system leaves an empty file when the suite is removed.
final class TemporaryUserDefaults {
    let defaults: UserDefaults

    private let folder: TemporaryFolder
    private let suiteName: String

    init() throws {
        self.folder = try TemporaryFolder()
        self.suiteName = self.folder.url.appending(path: "Defaults", directoryHint: .notDirectory).path(percentEncoded: false)
        guard let defaults = UserDefaults(suiteName: self.suiteName) else {
            preconditionFailure("UserDefaults rejected the suite name \(self.suiteName)")
        }
        self.defaults = defaults
    }

    deinit {
        self.defaults.removePersistentDomain(forName: self.suiteName)
    }
}
