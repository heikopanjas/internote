/// One row of the note list: a note, or in Open TODOs a note's heading and its open items.
internal enum NoteListRow: Equatable {
    case note(NoteSummary)
    case group(path: String, title: String)
    case todo(OpenTodo)

    /// The note the row belongs to.
    internal var path: String {
        switch self {
            case .note(let note):
                return note.path
            case .group(let path, _):
                return path
            case .todo(let todo):
                return todo.path
        }
    }

    /// The open items as rows, each run of one note's items under a heading with its title.
    internal static func rows(for todos: [OpenTodo]) -> [NoteListRow] {
        var rows: [NoteListRow] = []
        for todo in todos {
            if rows.last?.path != todo.path {
                rows.append(.group(path: todo.path, title: todo.noteTitle))
            }
            rows.append(.todo(todo))
        }
        return rows
    }
}
