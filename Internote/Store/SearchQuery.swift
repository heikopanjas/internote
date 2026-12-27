/// Turns typed search text into an FTS5 match expression.
internal enum SearchQuery {
    /// Each whitespace-separated term quoted, so FTS5 syntax in it is just text, and given a `*` for prefix matching; all
    /// terms must match. Nil when the text has no terms.
    internal static func matchExpression(_ text: String) -> String? {
        let terms = text.split(whereSeparator: \.isWhitespace).map { "\(Self.quoted($0))*" }
        return terms.isEmpty == true ? nil : terms.joined(separator: " ")
    }

    /// Text as FTS5 takes it literally.
    internal static func quoted(_ text: some StringProtocol) -> String {
        return "\"\(text.replacingOccurrences(of: "\"", with: "\"\""))\""
    }
}
