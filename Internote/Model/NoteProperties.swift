import Foundation

/// What the popup for a note's properties shows. A draft has neither a file nor dates.
internal struct NoteProperties: Equatable, Sendable {
    /// The note's file, and its path in the notes folder.
    internal struct File: Equatable, Sendable {
        internal let url: URL
        internal let path: String
    }

    internal let file: File?
    /// What the note itself says about its sharing.
    internal let sharing: NoteSharing?
    /// Without repeats, contexts first.
    internal let mentions: [ShownMention]
    /// Whether the sharing, the contexts, and the tags can be changed now.
    internal let isEditable: Bool
    /// What the note itself says; without it, the file's date counts.
    internal let created: Date?
    /// The text as it reads, without markup.
    internal let text: String
}
