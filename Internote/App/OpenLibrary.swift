/// The notes folder the app works on, with everything that belongs to it. The app has at most one, so a path of the sidebar never
/// meets the library of another folder.
@MainActor
internal struct OpenLibrary {
    internal let library: NotesLibrary
    /// Keeps the SQLite index in step with the library; nil when the index can't be opened.
    internal let indexer: NoteIndexer?

    /// Saves the notes and closes the index.
    internal func shutDown() async -> Void {
        await self.library.shutDown()
        await self.indexer?.shutDown()
    }
}
