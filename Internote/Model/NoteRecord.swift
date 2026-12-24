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
    internal let todos: [NoteTodo]
    /// Whether the note is deleted: its file has the file tag `@Trash`.
    internal let isTrashed: Bool
    /// The reader's text of the note, for search.
    internal let body: String

    /// Items that are open or partially done.
    internal var openTodos: Int {
        return self.todos.filter { $0.state != .done }.count
    }

    internal var doneTodos: Int {
        return self.todos.filter { $0.state == .done }.count
    }
}
