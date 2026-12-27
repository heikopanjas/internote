extension Query {
    /// The condition on the notes table, aliased `n`, with its parameter values.
    ///
    /// The full-text index has operators of its own, but contexts and tags are in other tables, so every term is a condition of its own.
    internal var condition: (sql: String, values: [SQLiteValue]) {
        switch self {
            case .context(let name):
                return ("EXISTS (SELECT 1 FROM note_contexts c WHERE c.path = n.path AND c.key = ?)", [.text(Mention.key(name))])
            case .tag(let name):
                return ("EXISTS (SELECT 1 FROM note_tags t WHERE t.path = n.path AND t.key = ?)", [.text(Mention.key(name))])
            case .word(let text), .phrase(let text):
                return ("n.rowid IN (SELECT rowid FROM notes_fts WHERE notes_fts MATCH ?)", [.text(self.match(text))])
            case .not(let query):
                let condition = query.condition
                return ("NOT \(condition.sql)", condition.values)
            case .and(let queries):
                return Self.joined(ArraySlice(queries.map(\.condition)), by: "AND")
            case .or(let queries):
                return Self.joined(ArraySlice(queries.map(\.condition)), by: "OR")
        }
    }

    /// The full-text expression that ranks the notes and marks what was found in them: any of the words and phrases the query asks for,
    /// without those it excludes. Nil without any.
    internal var relevance: String? {
        let terms = self.terms
        return terms.isEmpty == true ? nil : terms.joined(separator: " OR ")
    }

    private var terms: [String] {
        switch self {
            case .context, .tag, .not:
                return []
            case .word(let text), .phrase(let text):
                return [self.match(text)]
            case .and(let queries), .or(let queries):
                return queries.flatMap(\.terms)
        }
    }

    /// The full-text expression of a term: quoted, so everything in it is just text, and for a word its beginning.
    private func match(_ text: String) -> String {
        let quoted = SearchQuery.quoted(text)
        guard case .word = self else {
            return quoted
        }
        return "\(quoted)*"
    }

    /// Conditions in pairs of pairs: SQLite nests `a AND b AND c` as deep as it is long, and allows 1,000 levels.
    private static func joined(_ conditions: ArraySlice<(sql: String, values: [SQLiteValue])>, by sign: String) -> (sql: String, values: [SQLiteValue]) {
        guard conditions.count > 1 else {
            return conditions[conditions.startIndex]
        }
        let middle = conditions.startIndex + conditions.count / 2
        let left = Self.joined(conditions[..<middle], by: sign)
        let right = Self.joined(conditions[middle...], by: sign)
        return ("(\(left.sql) \(sign) \(right.sql))", left.values + right.values)
    }
}
