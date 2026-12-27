/// Text the user sends along with a message, such as a note.
internal struct AIAttachment: Equatable, Sendable {
    internal let title: String
    /// Its org source.
    internal let text: String
}
