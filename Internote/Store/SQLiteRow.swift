import SQLite3

/// The current row of a stepping statement. Valid only inside the row callback.
internal struct SQLiteRow {
    fileprivate let statement: OpaquePointer

    internal init(statement: OpaquePointer) {
        self.statement = statement
    }

    internal func integer(_ column: Int32) -> Int64 {
        return sqlite3_column_int64(self.statement, column)
    }

    /// The column's text; empty for null.
    internal func text(_ column: Int32) -> String {
        let count = Int(sqlite3_column_bytes(self.statement, column))
        return String(decoding: UnsafeBufferPointer(start: sqlite3_column_text(self.statement, column), count: count), as: UTF8.self)
    }

    internal func optionalText(_ column: Int32) -> String? {
        return sqlite3_column_type(self.statement, column) == SQLITE_NULL ? nil : self.text(column)
    }
}
