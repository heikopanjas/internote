import Foundation

@testable import Internote

extension LibraryConfiguration {
    /// Delays short enough for tests; `saveDelay` long by default, so autosave never races a test that inspects unsaved edits.
    static func testing(recovery: URL, saveDelay: Duration = .seconds(60), journalInterval: Duration = .milliseconds(20)) -> Self {
        return LibraryConfiguration(recoveryDirectory: recovery, saveDelay: saveDelay, journalInterval: journalInterval, watcherLatency: 0.05)
    }
}
