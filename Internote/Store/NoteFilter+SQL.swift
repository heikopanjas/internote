extension NoteFilter {
    /// Whether the note of the notes table, aliased `n`, is in the Trash.
    private static let isTrashed = "EXISTS (SELECT 1 FROM note_contexts d WHERE d.path = n.path AND d.key = '\(NoteTrash.key)')"

    /// The condition on the notes table, aliased `n`, with its parameter values. Only the Trash lists deleted notes.
    internal var condition: (sql: String, values: [SQLiteValue]) {
        guard self != .trash else {
            return (Self.isTrashed, [])
        }
        let selected = self.selection
        return ("(\(selected.sql) AND NOT \(Self.isTrashed))", selected.values)
    }

    private var selection: (sql: String, values: [SQLiteValue]) {
        switch self {
            case .all:
                return ("1", [])
            case .inbox:
                return ("NOT EXISTS (SELECT 1 FROM note_contexts c WHERE c.path = n.path)", [])
            case .context(let context):
                return ("EXISTS (SELECT 1 FROM note_contexts c WHERE c.path = n.path AND c.key = ?)", [.text(Mention.key(context))])
            case .tag(let tag):
                return ("EXISTS (SELECT 1 FROM note_tags t WHERE t.path = n.path AND t.key = ?)", [.text(Mention.key(tag))])
            case .openTodos:
                return ("n.open_todos > 0", [])
        }
    }
}
