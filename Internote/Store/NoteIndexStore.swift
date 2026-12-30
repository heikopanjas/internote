import Foundation
import IntertextHost

/// The derived SQLite index of the notes: one row per note with its tags, checklist items, and full text.
///
/// The org files stay the only source of truth; deleting the database loses nothing, because it is rebuilt from the notes.
/// The actor owns its own connection, and every write is one transaction per note.
internal actor NoteIndexStore {
    /// The most rows a search returns.
    internal static let searchLimit = 200

    internal let url: URL
    private var connection: SQLiteConnection?
    private var isClosed = false
    /// Whether the database turned out to be damaged, so only `rebuild()` helps.
    internal private(set) var isDamaged = false
    private var onDamage: @Sendable () -> Void = {}
    /// Runs before the database is used; a seam that lets tests have it fail.
    private let willUse: @Sendable () throws -> Void

    /// Opens the index at `url`, creating it, or rebuilding it empty when its schema version differs or the file is damaged.
    /// `discardingExisting` starts empty in any case, as after choosing another notes folder.
    /// - Throws: What keeps the index from being used now, such as another process that has it locked. It is left as it is then.
    internal init(url: URL, discardingExisting: Bool = false, willUse: @escaping @Sendable () throws -> Void = {}) throws {
        self.url = url
        self.willUse = willUse
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if discardingExisting == true {
            try Self.removeFiles(at: url)
        }
        self.connection = try Self.open(url)
    }

    private static func open(_ url: URL) throws -> SQLiteConnection {
        do {
            if let existing = try Self.openExisting(url) {
                return existing
            }
        }
        catch let error as SQLiteError where error.isDamage == true {
            // Reading it again wouldn't help. Anything else may pass, and is no reason to lose the index.
        }
        try Self.removeFiles(at: url)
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
            // Not while somebody else works with it.
            try existing.execute("BEGIN EXCLUSIVE; ROLLBACK")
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
        try Self.removeFiles(at: self.url)
        self.connection = try Self.open(self.url)
        self.isDamaged = false
    }

    /// Calls `action` once when using the database shows that it is damaged, whoever used it, and again only after a rebuild.
    internal func setDamageHandler(_ action: @escaping @Sendable () -> Void) -> Void {
        self.onDamage = action
    }

    /// Deletes the database and its write-ahead log files, and nothing else: with a folder or a link in the place of one of them, all stay.
    private static func removeFiles(at url: URL) throws -> Void {
        let paths = ["", "-wal", "-shm"].map { url.path(percentEncoded: false) + $0 }
        let files = try paths.filter { path in
            var info = stat()
            guard lstat(path, &info) == 0 else {
                return false
            }
            guard info.st_mode & S_IFMT == S_IFREG else {
                throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: path])
            }
            return true
        }
        for file in files {
            try FileManager.default.removeItem(atPath: file)
        }
    }

    /// Closes the connection; every later call throws `SQLiteError.closed`.
    internal func close() -> Void {
        self.connection = nil
        self.isClosed = true
    }

    /// Everything that needs the database goes through here, so damage is noticed wherever it shows first.
    private func using<Result>(_ work: (SQLiteConnection) throws -> Result) throws -> Result {
        guard let connection = self.connection else {
            throw self.isClosed == true ? SQLiteError.closed : .unavailable
        }
        do {
            try self.willUse()
            return try work(connection)
        }
        catch let error as SQLiteError where error.isDamage == true {
            if self.isDamaged == false, Self.isDamaged(connection, by: error) == true {
                self.isDamaged = true
                self.onDamage()
            }
            throw error
        }
    }

    /// A damaged file says so. The code for everything else that is wrong with a statement can also be about that statement alone, so then the
    /// tables are looked at.
    private static func isDamaged(_ connection: SQLiteConnection, by error: SQLiteError) -> Bool {
        guard error.isUnclear == true else {
            return true
        }
        do {
            for check in NoteIndexSchema.checks {
                try connection.run(check)
            }
            return false
        }
        catch {
            return (error as? SQLiteError)?.isDamage == true
        }
    }

    /// How many statements ran, and how many are kept prepared.
    internal func usage() throws -> (runs: Int, statements: Int) {
        return try self.using { ($0.runCount, $0.statementCount) }
    }

    // MARK: - Writing

    /// Stores the note, replacing its earlier row, in one transaction. Of a note whose disk version is unchanged at most the dates of its file are
    /// new, which its words don't depend on.
    /// - Returns: Whether the index changed.
    @discardableResult
    internal func upsert(_ record: NoteRecord) throws -> Bool {
        return try self.using { connection in
            let dates = [Self.seconds(record.created), Self.seconds(record.modified)]
            let stored = try connection.query("SELECT disk_version, created, modified FROM notes WHERE path = ?", [.text(record.path)]) {
                (version: $0.text(0), dates: [$0.integer(1), $0.integer(2)])
            }
            guard let row = stored.first, row.version == record.diskVersion else {
                try Self.insert(record, in: connection)
                return true
            }
            if row.dates != dates {
                try connection.run(
                    "UPDATE notes SET created = ?, modified = ? WHERE path = ? AND disk_version = ?",
                    dates.map(SQLiteValue.integer) + [.text(record.path), .text(record.diskVersion)])
            }
            return row.dates != dates
        }
    }

    private static func insert(_ record: NoteRecord, in connection: SQLiteConnection) throws -> Void {
        try connection.transaction {
            try Self.delete(record.path, in: connection)
            try connection.run(
                """
                INSERT INTO notes (path, id, title, created, modified, disk_version, is_trashed, sharing)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """,
                [
                    .text(record.path), .text(record.id), .text(record.title), .integer(Self.seconds(record.created)), .integer(Self.seconds(record.modified)),
                    .text(record.diskVersion), .integer(record.isTrashed == true ? 1 : 0), .text(record.sharing?.rawValue)
                ])
            let rowID = connection.lastInsertRowID
            for (table, names) in [("note_contexts", record.contexts), ("note_tags", record.tags)] {
                for name in names {
                    try connection.run(
                        "INSERT INTO \(table) (path, key, name) VALUES (?, ?, ?)", [.text(record.path), .text(Mention.key(name)), .text(name)])
                }
            }
            // The full-text row shares the note's rowid, so lists join it without scanning. Its tags hold the contexts too: the title
            // is stored without its mentions, and the ones in it are still found.
            try connection.run(
                "INSERT INTO notes_fts (rowid, path, title, body, tags) VALUES (?, ?, ?, ?, ?)",
                [.integer(rowID), .text(record.path), .text(record.title), .text(record.body), .text((record.contexts + record.tags).joined(separator: " "))])
        }
    }

    /// Removes the note and everything stored about it.
    /// - Returns: Whether there was one.
    @discardableResult
    internal func remove(path: String) throws -> Bool {
        return try self.using { connection in
            guard try connection.query("SELECT 1 FROM notes WHERE path = ?", [.text(path)], row: { $0.integer(0) }).isEmpty == false else {
                return false
            }
            try connection.transaction {
                try Self.delete(path, in: connection)
            }
            return true
        }
    }

    /// The paths of every stored note.
    internal func paths() throws -> Set<String> {
        return try self.using { Set(try $0.query("SELECT path FROM notes") { $0.text(0) }) }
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
        return try self.using { connection in
            return try connection.query(
                """
                SELECT \(Self.summaryColumns),
                  \(Self.firstLine)
                FROM notes n JOIN notes_fts f ON f.rowid = n.rowid
                WHERE \(condition.sql)
                ORDER BY \(Self.newest)
                """,
                condition.values, row: Self.summary)
        }
    }

    /// The notes matching every typed term as a prefix, within the filter, best first: the title weighs most, then tags, then
    /// the body. Empty text lists the filter's notes.
    internal func search(_ text: String, in filter: NoteFilter) throws -> [NoteSummary] {
        try Task.checkCancellation()
        guard let expression = SearchQuery.matchExpression(text) else {
            return try self.notes(in: filter)
        }
        let condition = filter.condition
        return try self.using { connection in
            return try connection.query(
                """
                SELECT \(Self.summaryColumns),
                  \(Self.snippet)
                FROM notes_fts f JOIN notes n ON n.rowid = f.rowid
                WHERE notes_fts MATCH ? AND \(condition.sql)
                ORDER BY \(Self.rank), n.path
                LIMIT \(Self.searchLimit)
                """,
                [.text(expression)] + condition.values, row: Self.summary)
        }
    }

    /// The notes a structured query selects, without deleted ones: those with the words it asks for first, the best match on top, and then
    /// the newest. Without a limit there are as many as there are.
    internal func notes(matching query: Query, limit: Int? = NoteIndexStore.searchLimit) throws -> [NoteSummary] {
        try Task.checkCancellation()
        let condition = query.condition
        let relevance = query.relevance
        // Materialized, or SQLite from macOS 26 on would do the whole search again for every note: thousands of times slower.
        let ranking = relevance.map { _ in "WITH m AS MATERIALIZED (SELECT rowid AS id, \(Self.rank) AS rank FROM notes_fts WHERE notes_fts MATCH ?)" }
        return try self.using { connection in
            // The first line comes from a query of its own: joined, SQLite would go through the whole ranking for every note.
            let found = try connection.query(
                """
                \(ranking ?? "")
                SELECT \(Self.summaryColumns),
                  (SELECT \(Self.firstLine) FROM notes_fts f WHERE f.rowid = n.rowid), n.rowid
                FROM notes n \(ranking == nil ? "" : "LEFT JOIN m ON m.id = n.rowid")
                WHERE \(condition.sql) AND \(NoteFilter.all.condition.sql)
                ORDER BY \(ranking == nil ? "" : "m.rank IS NULL, m.rank, ")\(Self.newest)
                LIMIT ?
                """,
                (relevance.map { [.text($0)] } ?? []) + condition.values + [.integer(Int64(limit ?? -1))]
            ) { (note: Self.summary($0), row: $0.integer(8)) }
            guard let relevance = relevance, found.isEmpty == false else {
                return found.map(\.note)
            }
            // Only for the notes that are listed: marking what was found takes far longer than finding it. The plus keeps the full-text index
            // from looking up the row numbers itself, which it does with a whole search for each of them. They are one value, so the statement is
            // always the same one.
            let rows = "[\(found.map { "\($0.row)" }.joined(separator: ","))]"
            let excerpts = try connection.query(
                "SELECT rowid, \(Self.snippet) FROM notes_fts WHERE notes_fts MATCH ? AND +rowid IN (SELECT value FROM json_each(?))", [.text(relevance), .text(rows)]
            ) {
                ($0.integer(0), $0.text(1))
            }
            let excerptOfRow = Dictionary(uniqueKeysWithValues: excerpts)
            return found.map { note, row in
                var note = note
                note.excerpt = excerptOfRow[row] ?? note.excerpt
                return note
            }
        }
    }

    /// Everything the sidebar shows: the counts, and for every entry the notes the search matches, without excerpts. One call, so all of it is from
    /// the same moment.
    ///
    /// All entries together need a single list of notes: each note says itself where it belongs. A query for each entry would do the same search
    /// again hundreds of times.
    internal func sidebar(matching text: String) throws -> SidebarContent {
        try Task.checkCancellation()
        var content = SidebarContent(counts: try self.counts())
        try Task.checkCancellation()
        let expression = SearchQuery.matchExpression(text)
        content.isSearching = expression != nil
        let rows = try self.using { connection in
            return try connection.query(
                """
                SELECT \(Self.summaryColumns), '', n.is_trashed
                FROM \(expression == nil ? "notes n" : "notes_fts f JOIN notes n ON n.rowid = f.rowid WHERE notes_fts MATCH ?")
                ORDER BY \(expression == nil ? Self.newest : "\(Self.rank), n.path")
                """,
                expression.map { [.text($0)] } ?? []
            ) { (note: Self.summary($0), isTrashed: $0.integer(8) != 0) }
        }
        try Task.checkCancellation()
        for filter in content.filters {
            content.notes[filter] = []
        }
        var keys: [String: String] = [:]
        let key = { (name: String) -> String in
            let key = keys[name] ?? Mention.key(name)
            keys[name] = key
            return key
        }
        let limit = expression == nil ? Int.max : Self.searchLimit
        for row in rows {
            for filter in Self.filters(of: row.note, isTrashed: row.isTrashed, key: key) where content.notes[filter].map({ $0.count < limit }) == true {
                content.notes[filter]?.append(row.note)
            }
        }
        return content
    }

    /// The entries that list a note, as `NoteFilter.condition` says it for one of them.
    private static func filters(of note: NoteSummary, isTrashed: Bool, key: (String) -> String) -> [NoteFilter] {
        guard isTrashed == false else {
            return [.trash]
        }
        let contexts = note.contexts.map { NoteFilter.context(key($0)) }.filter { $0 != .trash }
        return [.all] + (note.contexts.isEmpty == true ? [.inbox] : contexts) + note.tags.map { .tag(key($0)) }
    }

    /// The counts for the sidebar's library entries, contexts, and tags. Deleted notes count only for the Trash, which comes last.
    internal func counts() throws -> SidebarCounts {
        return try self.using { connection in
            var counts = SidebarCounts()
            let inbox = NoteFilter.inbox.condition.sql
            _ = try connection.query("SELECT count(*), coalesce(sum(\(inbox)), 0) FROM notes n WHERE \(NoteFilter.all.condition.sql)") { row in
                counts.all = Int(row.integer(0))
                counts.inbox = Int(row.integer(1))
            }
            // Of several spellings the first in binary order is shown, which is the capitalized one.
            let kept = "path NOT IN (SELECT path FROM notes WHERE is_trashed)"
            counts.contexts = try connection.query("SELECT min(name), count(*) FROM note_contexts WHERE \(kept) GROUP BY key ORDER BY key", row: Self.nameCount)
            let trashed = try connection.query("SELECT count(*) FROM notes WHERE is_trashed") { Int($0.integer(0)) }
            counts.contexts += trashed.filter { $0 > 0 }.map { NameCount(name: NoteTrash.mention.name, count: $0) }
            counts.tags = try connection.query("SELECT min(name), count(*) FROM note_tags WHERE \(kept) GROUP BY key ORDER BY key", row: Self.nameCount)
            return counts
        }
    }

    /// The newest note first. Of notes from the same second the order is that of their paths, so a rebuilt index has the same.
    private static let newest = "n.modified DESC, n.path"
    /// What `summary(_:)` reads, before the excerpt.
    private static let summaryColumns = """
        n.path, n.title, n.modified,
          (SELECT group_concat(name, char(31)) FROM note_contexts c WHERE c.path = n.path),
          (SELECT group_concat(name, char(31)) FROM note_tags t WHERE t.path = n.path),
          n.sharing, n.disk_version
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
            path: row.text(0), title: row.text(1), contexts: Self.names(row.optionalText(3)), tags: Self.names(row.optionalText(4)),
            modified: Date(timeIntervalSince1970: TimeInterval(row.integer(2))),
            sharing: row.optionalText(5).flatMap(NoteSharing.init(rawValue:)), version: DiskVersion(row.text(6)), excerpt: row.text(7))
    }

    private static func nameCount(_ row: SQLiteRow) -> NameCount {
        return NameCount(name: row.text(0), count: Int(row.integer(1)))
    }
}
