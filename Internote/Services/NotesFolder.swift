import Foundation

/// Keeps the notes folder as bookmark data in the preferences, so the folder is still found after a rename or a move.
@MainActor
internal struct NotesFolder {
    internal let preferences: Preferences

    internal func resolve() -> NotesFolderState {
        guard let data = self.preferences.notesFolderBookmark else {
            return .notChosen
        }
        var isStale = false
        guard let url = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &isStale) else {
            return .missing
        }
        if isStale == true {
            // The folder moved. The old data still resolves, so a failed refresh loses nothing and is tried again next time.
            try? self.choose(url)
        }
        return .chosen(url)
    }

    /// Stores the folder as the notes folder. Throws when the folder does not exist.
    internal func choose(_ url: URL) throws -> Void {
        self.preferences.notesFolderBookmark = try url.bookmarkData()
    }
}
