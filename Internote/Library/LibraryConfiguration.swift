import Foundation

/// Where the library keeps recovery records and how long it waits before saving, recording, and reading watcher events.
internal struct LibraryConfiguration: Sendable {
    internal static let live = LibraryConfiguration(
        recoveryDirectory: Self.supportDirectory.appending(path: "Recovery", directoryHint: .isDirectory),
        indexFile: Self.supportDirectory.appending(path: "index.sqlite", directoryHint: .notDirectory),
        draftFile: Self.supportDirectory.appending(path: "Draft.json", directoryHint: .notDirectory))

    private static let supportDirectory = URL.applicationSupportDirectory.appending(path: "com.panjas.internote", directoryHint: .isDirectory)

    internal var recoveryDirectory: URL
    /// The SQLite index database, derived from the notes.
    internal var indexFile: URL
    /// The draft of a new note that isn't saved yet.
    internal var draftFile: URL
    /// Autosave runs this long after the last edit.
    internal var saveDelay: Duration = .seconds(1)
    /// While edits continue, the recovery record and the draft of a new note are written at most this often, so a crash mid-edit loses at most this much.
    internal var recordInterval: Duration = .seconds(1)
    /// How long FSEvents collects changes before delivering them, in seconds.
    internal var watcherLatency: TimeInterval = 0.2
    internal var moves = FileMoves.live
    internal var makeWatcher: @Sendable (_ folder: URL, _ latency: TimeInterval) -> FileWatcher = { FileWatcher(folder: $0, latency: $1) }
}
