import Foundation

/// Where the library keeps recovery journals and how long it waits before saving, journaling, and reading watcher events.
internal struct LibraryConfiguration: Sendable {
    internal static let live = LibraryConfiguration(
        recoveryDirectory: URL.applicationSupportDirectory.appending(path: "com.panjas.internote/Recovery", directoryHint: .isDirectory))

    internal var recoveryDirectory: URL
    /// Autosave runs this long after the last edit.
    internal var saveDelay: Duration = .seconds(1)
    /// While edits continue, the recovery journal is written at most this often, so a crash mid-edit loses at most this much.
    internal var journalInterval: Duration = .seconds(1)
    /// How long FSEvents collects changes before delivering them, in seconds.
    internal var watcherLatency: TimeInterval = 0.2
}
