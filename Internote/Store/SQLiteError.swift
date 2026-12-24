/// An error SQLite reported: its extended result code and message.
internal struct SQLiteError: Error, Equatable, Sendable {
    /// The code a closed store reports, SQLite's `SQLITE_MISUSE`.
    internal static let closed = SQLiteError(code: 21, message: "the index is closed")

    internal let code: Int32
    internal let message: String

    /// Whether the database file itself is the problem, so trying again can't help: a missing table or column, a damaged file, or no
    /// database at all.
    internal var isDamage: Bool {
        // The low byte is the primary code: SQLITE_ERROR, SQLITE_CORRUPT, SQLITE_NOTADB.
        return [1, 11, 26].contains(self.code & 0xFF)
    }
}
