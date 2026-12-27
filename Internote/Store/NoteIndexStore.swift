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
        if let existing = try? Self.openExisting(url) {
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

    /// The database at `url` when every table can be used; nil for another version.
    private static func openExisting(_ url: URL) throws -> SQLiteConnection? {
        let existing = try SQLiteConnection(url: url)
        guard try existing.userVersion() == NoteIndexSchema.version else {
            return nil
        }
        try existing.execute(NoteIndexSchema.pragmas)
        for check in NoteIndexSchema.checks {
            try existing.run(check)
        }
        return existing
    }

    /// Starts over with an empty database, after the file turned out to be damaged. The notes have to be stored again.
    internal func rebuild() throws -> Void {
        // SQLite must let go of the file before it is deleted.
        self.connection = nil
        Self.removeFiles(at: self.url)
        self.connection = try Self.open(self.url)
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
                INSERT INTO notes (path, id, title, created, modified, disk_version, open_todos, done_todos, is_trashed)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                [
                    .text(record.path), .text(record.id), .text(record.title), .integer(Self.seconds(record.created)), .integer(Self.seconds(record.modified)),
                    .text(record.diskVersion), .integer(Int64(record.openTodos)), .integer(Int64(record.doneTodos)),
                    .integer(record.isTrashed == true ? 1 : 0)
                ])
            let rowID = connection.lastInsertRowID
            for (table, names) in [("note_contexts", record.contexts), ("note_tags", record.tags)] {
                for name in names {
                    try connection.run(
                        "INSERT INTO \(table) (path, key, name) VALUES (?, ?, ?)", [.text(record.path), .text(Mention.key(name)), .text(name)])
                }
            }
            for todo in record.todos {
                try connection.run(
                    "INSERT INTO todos (path, offset, text, state) VALUES (?, ?, ?, ?)",
                    [.text(record.path), .integer(Int64(todo.offset)), .text(todo.text), .integer(todo.state.rawValue)])
            }
            // The full-text row shares the note's rowid, so lists join it without scanning. Its tags hold the contexts too: the title
            // is stored without its mentions, and the ones in it are still found.
            try connection.run(
                "INSERT INTO notes_fts (rowid, path, title, body, tags) VALUES (?, ?, ?, ?, ?)",
                [.integer(rowID), .text(record.path), .text(record.title), .text(record.body), .text((record.contexts + record.tags).joined(separator: " "))])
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
            SELECT \(Self.summaryColumns),
              \(Self.firstLine)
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
            SELECT \(Self.summaryColumns),
              \(Self.snippet)
            FROM notes_fts f JOIN notes n ON n.rowid = f.rowid
            WHERE notes_fts MATCH ? AND \(condition.sql)
            ORDER BY \(Self.rank)
            LIMIT \(Self.searchLimit)
            """,
            [.text(expression)] + condition.values, row: Self.summary)
    }

    /// The notes a structured query selects, without deleted ones: those with the words it asks for first, the best match on top, and then
    /// the newest. Without a limit there are as many as there are.
    internal func notes(matching query: Query, limit: Int? = NoteIndexStore.searchLimit) throws -> [NoteSummary] {
        let condition = query.condition
        let relevance = query.relevance
        // Materialized, or SQLite from macOS 26 on would do the whole search again for every note: thousands of times slower.
        let ranking = relevance.map { _ in "WITH m AS MATERIALIZED (SELECT rowid AS id, \(Self.rank) AS rank FROM notes_fts WHERE notes_fts MATCH ?)" }
        let connection = try self.open()
        // The first line comes from a query of its own: joined, SQLite would go through the whole ranking for every note.
        let found = try connection.query(
            """
            \(ranking ?? "")
            SELECT \(Self.summaryColumns),
              (SELECT \(Self.firstLine) FROM notes_fts f WHERE f.rowid = n.rowid), n.rowid
            FROM notes n \(ranking == nil ? "" : "LEFT JOIN m ON m.id = n.rowid")
            WHERE \(condition.sql) AND \(NoteFilter.all.condition.sql)
            ORDER BY \(ranking == nil ? "" : "m.rank IS NULL, m.rank, ")n.modified DESC
            LIMIT \(limit ?? -1)
            """,
            (relevance.map { [.text($0)] } ?? []) + condition.values
        ) { (note: Self.summary($0), row: $0.integer(8)) }
        guard let relevance = relevance else {
            return found.map(\.note)
        }
        // Only for the notes that are listed: marking what was found takes far longer than finding it. The plus keeps the full-text index
        // from looking up the row numbers itself, which it does with a whole search for each of them.
        let rows = found.map { "\($0.row)" }.joined(separator: ",")
        let excerpts = try connection.query("SELECT rowid, \(Self.snippet) FROM notes_fts WHERE notes_fts MATCH ? AND +rowid IN (\(rows))", [.text(relevance)]) {
            ($0.integer(0), $0.text(1))
        }
        let excerptOfRow = Dictionary(uniqueKeysWithValues: excerpts)
        return found.map { note, row in
            var note = note
            note.excerpt = excerptOfRow[row] ?? note.excerpt
            return note
        }
    }

    /// Everything the sidebar shows: the counts, and for every entry the notes the search matches. Open TODOs without a search has the
    /// open items under their notes; with one, the matching notes that have open items. One call, so all of it is from the same moment.
    internal func sidebar(matching text: String) throws -> SidebarContent {
        var content = SidebarContent(counts: try self.counts())
        content.isSearching = SearchQuery.matchExpression(text) != nil
        for filter in content.filters {
            if filter == .openTodos, content.isSearching == false {
                content.todos = try self.openTodos()
            }
            else {
                content.notes[filter] = try self.search(text, in: filter)
            }
        }
        return content
    }

    /// The counts for the sidebar's library entries, contexts, and tags. Deleted notes count only for the Trash, which comes last.
    internal func counts() throws -> SidebarCounts {
        let connection = try self.open()
        var counts = SidebarCounts()
        let inbox = NoteFilter.inbox.condition.sql
        _ = try connection.query("SELECT count(*), coalesce(sum(\(inbox)), 0), coalesce(sum(n.open_todos), 0) FROM notes n WHERE \(NoteFilter.all.condition.sql)") { row in
            counts.all = Int(row.integer(0))
            counts.inbox = Int(row.integer(1))
            counts.openTodos = Int(row.integer(2))
        }
        // Of several spellings the first in binary order is shown, which is the capitalized one.
        let kept = "path NOT IN (SELECT path FROM notes WHERE is_trashed)"
        counts.contexts = try connection.query("SELECT min(name), count(*) FROM note_contexts WHERE \(kept) GROUP BY key ORDER BY key", row: Self.nameCount)
        let trashed = try connection.query("SELECT count(*) FROM notes WHERE is_trashed") { Int($0.integer(0)) }
        counts.contexts += trashed.filter { $0 > 0 }.map { NameCount(name: NoteTrash.mention.name, count: $0) }
        counts.tags = try connection.query("SELECT min(name), count(*) FROM note_tags WHERE \(kept) GROUP BY key ORDER BY key", row: Self.nameCount)
        return counts
    }

    /// The open and partially done checklist items and TODO headings of the notes the filter selects, grouped by note, newest
    /// note first, in file order within a note.
    internal func openTodos(in filter: NoteFilter = .all) throws -> [OpenTodo] {
        let condition = filter.condition
        return try self.open().query(
            """
            SELECT t.path, n.title, t.offset, t.text, t.state, n.disk_version
            FROM todos t JOIN notes n ON n.path = t.path
            WHERE t.state != \(TodoState.done.rawValue) AND \(condition.sql)
            ORDER BY n.modified DESC, n.path, t.offset
            """,
            condition.values
        ) { row in
            // Done items are filtered out, so a state is open or partial.
            let state: TodoState = row.integer(4) == TodoState.partial.rawValue ? .partial : .open
            let todo = NoteTodo(offset: Int(row.integer(2)), text: row.text(3), state: state)
            return OpenTodo(path: row.text(0), noteTitle: row.text(1), todo: todo, diskVersion: row.text(5))
        }
    }

    /// The path of the note with this org `:ID:`, for `id:` links.
    internal func path(forID id: String) throws -> String? {
        return try self.open().query("SELECT path FROM notes WHERE id = ? COLLATE NOCASE ORDER BY path LIMIT 1", [.text(id)]) { $0.text(0) }.first
    }

    /// What `summary(_:)` reads, before the excerpt.
    private static let summaryColumns = """
        n.path, n.title, n.modified, n.open_todos, n.done_todos,
          (SELECT group_concat(name, char(31)) FROM note_contexts c WHERE c.path = n.path),
          (SELECT group_concat(name, char(31)) FROM note_tags t WHERE t.path = n.path)
        """
    /// The first line of a note's body in the full-text table, aliased `f`.
    private static let firstLine = "substr(f.body, 1, instr(f.body || char(10), char(10)) - 1)"
    private static let snippet = "snippet(notes_fts, 2, char(2), char(3), '…', 12)"
    /// How well a note matches, the best first: the title weighs most, then contexts and tags, then the body.
    private static let rank = "bm25(notes_fts, 0, 5.0, 1.0, 2.0)"

    private static func names(_ list: String?) -> [String] {
        return list.map { $0.split(separator: "\u{1F}").map(String.init) } ?? []
    }

    private static func summary(_ row: SQLiteRow) -> NoteSummary {
        return NoteSummary(
            path: row.text(0), title: row.text(1), contexts: Self.names(row.optionalText(5)), tags: Self.names(row.optionalText(6)),
            modified: Date(timeIntervalSince1970: TimeInterval(row.integer(2))), openTodos: Int(row.integer(3)), doneTodos: Int(row.integer(4)),
            excerpt: row.text(7))
    }

    private static func nameCount(_ row: SQLiteRow) -> NameCount {
        return NameCount(name: row.text(0), count: Int(row.integer(1)))
    }
}
