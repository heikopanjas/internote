import Foundation

/// The derived SQLite index of the notes: one row per note with its tags, checklist items, and full text.
///
/// The org files stay the only source of truth; deleting the database loses nothing, because it is rebuilt from the notes.
/// The actor owns its own connection, and every write is one transaction per note.
internal actor NoteIndexStore {
    /// The most rows a search returns.
    internal static let searchLimit = 200

    internal let url: URL
    private var connection: SQLiteConnection?

    /// Opens the index at `url`, creating it, or rebuilding it empty when its schema version differs or it can't be read.
    /// `discardingExisting` starts empty in any case, as after choosing another notes folder.
    internal init(url: URL, discardingExisting: Bool = false) throws {
        self.url = url
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if discardingExisting == true {
            Self.removeFiles(at: url)
        }
        self.connection = try Self.open(url)
    }

    private static func open(_ url: URL) throws -> SQLiteConnection {
        if let existing = try? SQLiteConnection(url: url), (try? existing.userVersion()) == NoteIndexSchema.version {
            try existing.execute(NoteIndexSchema.pragmas)
            return existing
        }
        Self.removeFiles(at: url)
        let connection = try SQLiteConnection(url: url)
        try connection.execute(NoteIndexSchema.pragmas)
        try connection.transaction {
            try connection.execute(NoteIndexSchema.tables)
            try connection.setUserVersion(NoteIndexSchema.version)
        }
        return connection
    }

    /// Deletes the database and its write-ahead log files.
    private static func removeFiles(at url: URL) -> Void {
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(at: URL(filePath: url.path(percentEncoded: false) + suffix))
        }
    }

    /// Closes the connection; every later call throws `SQLiteError.closed`.
    internal func close() -> Void {
        self.connection = nil
    }

    private func open() throws -> SQLiteConnection {
        guard let connection = self.connection else {
            throw SQLiteError.closed
        }
        return connection
    }

    // MARK: - Writing

    /// Stores the note, replacing its earlier row, in one transaction. A note whose disk version is unchanged is skipped.
    /// - Returns: Whether the index changed.
    @discardableResult
    internal func upsert(_ record: NoteRecord) throws -> Bool {
        let connection = try self.open()
        let stored = try connection.query("SELECT disk_version FROM notes WHERE path = ?", [.text(record.path)]) { $0.text(0) }
        if stored == [record.diskVersion] {
            return false
        }
        try connection.transaction {
            try Self.delete(record.path, in: connection)
            try connection.run(
                """
                INSERT INTO notes (path, id, title, context, created, modified, disk_version, open_todos, done_todos)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                [
                    .text(record.path), .text(record.id), .text(record.title), .text(record.context), .integer(Self.seconds(record.created)),
                    .integer(Self.seconds(record.modified)), .text(record.diskVersion), .integer(Int64(record.openTodos)),
                    .integer(Int64(record.doneTodos))
                ])
            let rowID = connection.lastInsertRowID
            for tag in record.tags {
                try connection.run("INSERT INTO note_tags (path, tag) VALUES (?, ?)", [.text(record.path), .text(tag)])
            }
            for todo in record.todos {
                try connection.run(
                    "INSERT INTO todos (path, offset, text, state) VALUES (?, ?, ?, ?)",
                    [.text(record.path), .integer(Int64(todo.offset)), .text(todo.text), .integer(todo.state.rawValue)])
            }
            // The full-text row shares the note's rowid, so lists join it without scanning.
            try connection.run(
                "INSERT INTO notes_fts (rowid, path, title, body, tags) VALUES (?, ?, ?, ?, ?)",
                [.integer(rowID), .text(record.path), .text(record.title), .text(record.body), .text(record.tags.joined(separator: " "))])
        }
        return true
    }

    /// Removes the note and everything stored about it.
    internal func remove(path: String) throws -> Void {
        let connection = try self.open()
        try connection.transaction {
            try Self.delete(path, in: connection)
        }
    }

    /// The paths of every stored note.
    internal func paths() throws -> Set<String> {
        return Set(try self.open().query("SELECT path FROM notes") { $0.text(0) })
    }

    private static func delete(_ path: String, in connection: SQLiteConnection) throws -> Void {
        try connection.run("DELETE FROM notes_fts WHERE rowid = (SELECT rowid FROM notes WHERE path = ?)", [.text(path)])
        try connection.run("DELETE FROM notes WHERE path = ?", [.text(path)])
    }

    private static func seconds(_ date: Date) -> Int64 {
        return Int64(date.timeIntervalSince1970.rounded(.down))
    }

    // MARK: - Reading

    /// The notes the filter selects, newest first.
    internal func notes(in filter: NoteFilter) throws -> [NoteSummary] {
        let condition = filter.condition
        return try self.open().query(
            """
            SELECT n.path, n.title, n.context, n.modified, n.open_todos, n.done_todos,
              (SELECT group_concat(tag, char(31)) FROM note_tags t WHERE t.path = n.path),
              substr(f.body, 1, instr(f.body || char(10), char(10)) - 1)
            FROM notes n JOIN notes_fts f ON f.rowid = n.rowid
            WHERE \(condition.sql)
            ORDER BY n.modified DESC
            """,
            condition.values, row: Self.summary)
    }

    /// The notes matching every typed term as a prefix, within the filter, best first: the title weighs most, then tags, then
    /// the body. Empty text lists the filter's notes.
    internal func search(_ text: String, in filter: NoteFilter) throws -> [NoteSummary] {
        guard let expression = SearchQuery.matchExpression(text) else {
            return try self.notes(in: filter)
        }
        let condition = filter.condition
        return try self.open().query(
            """
            SELECT n.path, n.title, n.context, n.modified, n.open_todos, n.done_todos,
              (SELECT group_concat(tag, char(31)) FROM note_tags t WHERE t.path = n.path),
              snippet(notes_fts, 2, char(2), char(3), '…', 12)
            FROM notes_fts f JOIN notes n ON n.rowid = f.rowid
            WHERE notes_fts MATCH ? AND \(condition.sql)
            ORDER BY bm25(notes_fts, 0, 5.0, 1.0, 2.0)
            LIMIT \(Self.searchLimit)
            """,
            [.text(expression)] + condition.values, row: Self.summary)
    }

    /// The counts for the sidebar's library entries, contexts, and tags.
    internal func counts() throws -> SidebarCounts {
        let connection = try self.open()
        var counts = SidebarCounts()
        _ = try connection.query("SELECT count(*), coalesce(sum(context IS NULL), 0), coalesce(sum(open_todos), 0) FROM notes") { row in
            counts.all = Int(row.integer(0))
            counts.inbox = Int(row.integer(1))
            counts.openTodos = Int(row.integer(2))
        }
        counts.contexts = try connection.query(
            "SELECT context, count(*) FROM notes WHERE context IS NOT NULL GROUP BY context ORDER BY context COLLATE NOCASE", row: Self.nameCount)
        counts.tags = try connection.query("SELECT tag, count(*) FROM note_tags GROUP BY tag ORDER BY tag", row: Self.nameCount)
        return counts
    }

    /// The open and partially done checklist items and TODO headings of the notes the filter selects, grouped by note, newest
    /// note first, in file order within a note.
    internal func openTodos(in filter: NoteFilter = .all) throws -> [OpenTodo] {
        let condition = filter.condition
        return try self.open().query(
            """
            SELECT t.path, n.title, t.offset, t.text, t.state
            FROM todos t JOIN notes n ON n.path = t.path
            WHERE t.state != \(TodoState.done.rawValue) AND \(condition.sql)
            ORDER BY n.modified DESC, n.path, t.offset
            """,
            condition.values
        ) { row in
            // Done items are filtered out, so a state is open or partial.
            let state: TodoState = row.integer(4) == TodoState.partial.rawValue ? .partial : .open
            return OpenTodo(path: row.text(0), noteTitle: row.text(1), todo: NoteTodo(offset: Int(row.integer(2)), text: row.text(3), state: state))
        }
    }

    /// The path of the note with this org `:ID:`, for `id:` links.
    internal func path(forID id: String) throws -> String? {
        return try self.open().query("SELECT path FROM notes WHERE id = ? COLLATE NOCASE ORDER BY path LIMIT 1", [.text(id)]) { $0.text(0) }.first
    }

    private static func summary(_ row: SQLiteRow) -> NoteSummary {
        return NoteSummary(
            path: row.text(0), title: row.text(1), context: row.optionalText(2),
            tags: row.optionalText(6).map { $0.split(separator: "\u{1F}").map(String.init) } ?? [],
            modified: Date(timeIntervalSince1970: TimeInterval(row.integer(3))), openTodos: Int(row.integer(4)), doneTodos: Int(row.integer(5)),
            excerpt: row.text(7))
    }

    private static func nameCount(_ row: SQLiteRow) -> NameCount {
        return NameCount(name: row.text(0), count: Int(row.integer(1)))
    }
}
