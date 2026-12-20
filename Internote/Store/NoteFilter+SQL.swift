extension NoteFilter {
    /// The condition on the notes table, aliased `n`, with its parameter values.
    internal var condition: (sql: String, values: [SQLiteValue]) {
        switch self {
            case .all:
                return ("1", [])
            case .inbox:
                return ("n.context IS NULL", [])
            case .context(let context):
                return ("n.context = ?", [.text(context)])
            case .tag(let tag):
                // The tag column compares without case, so the filter does too.
                return ("EXISTS (SELECT 1 FROM note_tags t WHERE t.path = n.path AND t.tag = ?)", [.text(tag)])
            case .openTodos:
                return ("n.open_todos > 0", [])
        }
    }
}
