import IntertextHost

/// A heading of a note, for links to it.
internal struct NoteHeading: Equatable, Sendable {
    internal let title: String
    internal let level: Int
    /// Where its line starts in the source, as a UTF-8 offset.
    internal let place: Int
    internal let id: String?
    internal let customID: String?
    /// The text of the whole note when the heading was listed. A heading without an ID is only surely the same one in the same text.
    internal let version: DiskVersion
}
