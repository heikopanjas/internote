/// One open checklist item or TODO heading, with the note it belongs to, for the Open TODOs list.
internal struct OpenTodo: Equatable, Sendable {
    internal let path: String
    internal let noteTitle: String
    /// The item, with its offset in the file's `diskVersion`.
    internal let todo: NoteTodo
    internal let diskVersion: String
}
