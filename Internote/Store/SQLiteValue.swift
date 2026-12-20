/// A value bound to a statement parameter.
internal enum SQLiteValue: Equatable, Sendable {
    case integer(Int64)
    case text(String)
    case null

    /// Text, or null for nil.
    internal static func text(_ value: String?) -> SQLiteValue {
        return value.map { SQLiteValue.text($0) } ?? .null
    }
}
