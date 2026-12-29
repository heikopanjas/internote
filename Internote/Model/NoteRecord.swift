import Foundation

/// What the index stores about one note, extracted from its parsed document.
internal struct NoteRecord: Equatable, Sendable {
    /// The path relative to the notes folder.
    internal let path: String
    internal let id: String?
    /// The title as the lists show it.
    internal let title: String
    /// The file tags with a leading `@` and the `#+CATEGORY:`, without repeats ignoring case and without the Trash; none means Inbox.
    internal let contexts: [String]
    internal let created: Date
    internal let modified: Date
    internal let diskVersion: String
    /// The other file tags and the headings' tags, case kept, without repeats ignoring case.
    internal let tags: [String]
    /// Whether the note is deleted: its file has the file tag `@Trash`.
    internal let isTrashed: Bool
    /// What the note says about its sharing, only for lists: whatever sends a note reads it from the note itself.
    internal let sharing: NoteSharing?
    /// The reader's text of the note, for search.
    internal let body: String
}
