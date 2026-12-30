/// An error SQLite reported: its extended result code and message.
internal struct SQLiteError: Error, Equatable, Sendable {
    /// The code a closed store reports, SQLite's `SQLITE_MISUSE`.
    internal static let closed = SQLiteError(code: 21, message: "the index is closed")

    /// The code of a store whose database couldn't be made again after it was damaged, SQLite's `SQLITE_CANTOPEN`.
    internal static let unavailable = SQLiteError(code: 14, message: "the index can't be opened")

    internal let code: Int32
    internal let message: String

    /// Whether somebody else has the database locked, which passes: `SQLITE_BUSY` or `SQLITE_LOCKED`.
    internal var isBusy: Bool {
        return [5, 6].contains(self.code & 0xFF)
    }

    /// Whether the database file itself is the problem, so trying again can't help: a missing table or column, a damaged file, or no
    /// database at all.
    internal var isDamage: Bool {
        // The low byte is the primary code: SQLITE_ERROR, SQLITE_CORRUPT, SQLITE_NOTADB.
        return self.isUnclear == true || [11, 26].contains(self.code & 0xFF)
    }

    /// Whether the statement can be the problem as well as the database: `SQLITE_ERROR`.
    internal var isUnclear: Bool {
        return self.code & 0xFF == 1
    }
}
