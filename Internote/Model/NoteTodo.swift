/// One checklist item or TODO heading of a note.
internal struct NoteTodo: Equatable, Sendable {
    /// The UTF-8 offset of the checkbox or the TODO keyword in the file.
    internal let offset: Int
    internal let text: String
    internal let state: TodoState
}
