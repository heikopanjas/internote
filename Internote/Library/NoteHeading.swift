/// A heading of a note, for links to it.
internal struct NoteHeading: Equatable, Sendable {
    internal let title: String
    internal let level: Int
    /// Where its line starts in the source, as a UTF-8 offset.
    internal let place: Int
    internal let id: String?
    internal let customID: String?
}
