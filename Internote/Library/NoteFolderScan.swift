import Foundation

/// What reading a whole notes folder found.
internal struct NoteFolderScan: Sendable {
    internal var contents: [NoteFileContent] = []
    /// The files and folders that couldn't be read. Nothing is known about the notes in them.
    internal var unread: [URL] = []

    /// Whether `url` or a folder it is in couldn't be read, so its absence from `contents` doesn't mean that it is gone.
    internal func isUnread(_ url: URL) -> Bool {
        let path = url.pathComponents
        return self.unread.contains { path.starts(with: $0.pathComponents) }
    }
}
