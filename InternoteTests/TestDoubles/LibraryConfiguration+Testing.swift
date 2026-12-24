import Foundation

@testable import Internote

extension LibraryConfiguration {
    /// Delays short enough for tests; `saveDelay` long by default, so autosave never races a test that inspects unsaved edits.
    static func testing(recovery: URL, saveDelay: Duration = .seconds(60), recordInterval: Duration = .milliseconds(20)) -> Self {
        return LibraryConfiguration(
            recoveryDirectory: recovery, indexFile: recovery.appending(path: "index.sqlite"), saveDelay: saveDelay, recordInterval: recordInterval,
            watcherLatency: 0.05)
    }
}
