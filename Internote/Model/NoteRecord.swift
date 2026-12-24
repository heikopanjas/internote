import Foundation

/// What the index stores about one note, extracted from its parsed document.
internal struct NoteRecord: Equatable, Sendable {
    /// The path relative to the notes folder.
    internal let path: String
    internal let id: String?
    /// The title as it is shown, without mentions.
    internal let title: String
    /// The `#+CATEGORY:` and every `@Name` in the title and the text, without repeats ignoring case; none means Inbox.
    internal let contexts: [String]
    internal let created: Date
    internal let modified: Date
    internal let diskVersion: String
    /// File tags, heading tags, and every `#name` in the title and the text, case kept, without repeats ignoring case.
    internal let tags: [String]
    internal let todos: [NoteTodo]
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
