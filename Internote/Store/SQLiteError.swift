/// An error SQLite reported: its extended result code and message.
internal struct SQLiteError: Error, Equatable, Sendable {
    /// The code a closed store reports, SQLite's `SQLITE_MISUSE`.
    internal static let closed = SQLiteError(code: 21, message: "the index is closed")

    internal let code: Int32
    internal let message: String
}
