import Foundation
import SQLite3

/// One connection to an SQLite database, with a cache of the prepared statements that were used last.
///
/// Not thread-safe: `NoteIndexStore`, an actor, is its only owner. Foreign keys are on.
internal final class SQLiteConnection {
    /// How long to wait for a lock of another connection, in milliseconds.
    private static let patience: Int32 = 2_000
    /// Tells SQLite to copy bound text, which Swift frees after the call.
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    /// The most prepared statements that are kept. A structured query has a statement for each shape it can have, so there is no end of them.
    internal static let statementLimit = 64

    private let handle: OpaquePointer
    /// With the number of the run that used it last.
    private var statements: [String: (pointer: OpaquePointer, lastRun: Int)] = [:]
    /// How many statements ran.
    internal private(set) var runCount = 0

    /// Opens or creates the database file at `url`.
    internal init(url: URL) throws {
        var handle: OpaquePointer?
        let result = sqlite3_open_v2(url.path(percentEncoded: false), &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil)
        guard result == SQLITE_OK, let opened = handle else {
            // SQLite hands back a handle even when opening fails, which carries the message and must be closed.
            let error = SQLiteError(code: result, message: String(cString: sqlite3_errmsg(handle)))
            sqlite3_close_v2(handle)
            throw error
        }
        self.handle = opened
        sqlite3_busy_timeout(opened, Self.patience)
        try self.execute("PRAGMA foreign_keys = ON")
    }

    deinit {
        for statement in self.statements.values {
            sqlite3_finalize(statement.pointer)
        }
        sqlite3_close_v2(self.handle)
    }

    /// Runs one or more statements without parameters or results, such as a schema.
    internal func execute(_ sql: String) throws -> Void {
        if sqlite3_exec(self.handle, sql, nil, nil, nil) != SQLITE_OK {
            throw self.lastError()
        }
    }

    /// Runs one statement with `values` bound to its parameters, in order.
    internal func run(_ sql: String, _ values: [SQLiteValue] = []) throws -> Void {
        try self.step(sql, values, row: nil)
    }

    /// Runs one query and maps each row.
    internal func query<Row>(_ sql: String, _ values: [SQLiteValue] = [], row: @escaping (SQLiteRow) -> Row) throws -> [Row] {
        var rows: [Row] = []
        try self.step(sql, values) { rows.append(row($0)) }
        return rows
    }

    /// How many prepared statements are kept.
    internal var statementCount: Int {
        return self.statements.count
    }

    /// The rowid of the last inserted row.
    internal var lastInsertRowID: Int64 {
        return sqlite3_last_insert_rowid(self.handle)
    }

    /// Runs `body` in a transaction that commits when it returns and rolls back when it throws.
    internal func transaction<Result>(_ body: () throws -> Result) throws -> Result {
        try self.execute("BEGIN IMMEDIATE")
        do {
            let result = try body()
            try self.execute("COMMIT")
            return result
        }
        catch {
            try? self.execute("ROLLBACK")
            throw error
        }
    }

    /// The database's `PRAGMA user_version`.
    internal func userVersion() throws -> Int64 {
        var version: Int64 = 0
        try self.step("PRAGMA user_version", []) { version = $0.integer(0) }
        return version
    }

    internal func setUserVersion(_ version: Int64) throws -> Void {
        try self.execute("PRAGMA user_version = \(version)")
    }

    private func step(_ sql: String, _ values: [SQLiteValue], row: ((SQLiteRow) -> Void)?) throws -> Void {
        let statement = try self.prepared(sql)
        defer {
            sqlite3_reset(statement)
            sqlite3_clear_bindings(statement)
        }
        for (index, value) in values.enumerated() where Self.bind(value, at: Int32(index + 1), of: statement) != SQLITE_OK {
            throw self.lastError()
        }
        var result = sqlite3_step(statement)
        while result == SQLITE_ROW {
            row?(SQLiteRow(statement: statement))
            result = sqlite3_step(statement)
        }
        if result != SQLITE_DONE {
            throw self.lastError()
        }
    }

    private static func bind(_ value: SQLiteValue, at position: Int32, of statement: OpaquePointer) -> Int32 {
        switch value {
            case .integer(let integer):
                return sqlite3_bind_int64(statement, position, integer)
            case .text(let text):
                // With its length, since a note may contain a NUL character, which would end the text otherwise.
                return sqlite3_bind_text(statement, position, text, Int32(text.utf8.count), Self.transient)
            case .null:
                return sqlite3_bind_null(statement, position)
        }
    }

    private func prepared(_ sql: String) throws -> OpaquePointer {
        self.runCount += 1
        if let statement = self.statements[sql] {
            self.statements[sql]?.lastRun = self.runCount
            return statement.pointer
        }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(self.handle, sql, -1, &statement, nil) == SQLITE_OK, let prepared = statement else {
            throw self.lastError()
        }
        if self.statements.count >= Self.statementLimit, let oldest = self.statements.min(by: { $0.value.lastRun < $1.value.lastRun }) {
            sqlite3_finalize(oldest.value.pointer)
            self.statements[oldest.key] = nil
        }
        self.statements[sql] = (prepared, self.runCount)
        return prepared
    }

    private func lastError() -> SQLiteError {
        return SQLiteError(code: sqlite3_extended_errcode(self.handle), message: String(cString: sqlite3_errmsg(self.handle)))
    }
}
