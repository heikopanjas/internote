/// One open checklist item or TODO heading, with the note it belongs to, for the Open TODOs list.
internal struct OpenTodo: Equatable, Sendable {
    internal let path: String
    internal let noteTitle: String
    internal let todo: NoteTodo
}
