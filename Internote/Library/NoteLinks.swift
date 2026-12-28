import Foundation

/// Finds the notes that links in notes lead to.
@MainActor
internal struct NoteLinks {
    internal nonisolated static let idPrefix = "id:"
    internal nonisolated static let filePrefix = "file:"

    internal let library: NotesLibrary
    /// Nil without an index, in which case no note is found by its ID.
    internal let store: NoteIndexStore?

    internal func note(withIDIn destination: String) async -> URL? {
        let id = String(destination.dropFirst(Self.idPrefix.count))
        guard let path = try? await self.store?.path(forID: id) else {
            return nil
        }
        return self.library.folder.appending(path: path)
    }

    /// The path starts at `note`, the one the link is in; without one at the notes folder. Files that are no notes of the folder aren't found.
    internal func note(atFile destination: String, from note: URL?) -> URL? {
        // What follows `::` is a place in the file; a single colon belongs to its name.
        let path = destination.dropFirst(Self.filePrefix.count).components(separatedBy: "::")[0]
        let url = (note?.deletingLastPathComponent() ?? self.library.folder).appending(path: path).standardizedFileURL
        return self.library.live.fileKey(for: url) != nil && NoteFiles.isNote(url, in: self.library.folder) == true ? url : nil
    }
}
