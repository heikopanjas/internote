import Foundation

/// A structured query for notes, such as `@Home AND (#shopping OR milk) NOT "oat milk"`.
///
/// `@name` and `#name` stand for a context and a tag, a word for every word that starts with it, and text in quotes for exactly that text.
/// Terms side by side must all match. `NOT` binds before `AND`, and `AND` before `OR`; the operators are in capitals, so the same words in
/// lowercase are searched for.
internal indirect enum Query: Equatable, Sendable {
    case context(String)
    case tag(String)
    case word(String)
    case phrase(String)
    case not(Query)
    case and([Query])
    case or([Query])

    /// The query a text stands for; nil when there is nothing to search for.
    internal init?(_ text: String) throws(QueryError) {
        var parser = QueryParser(text)
        guard let query = try parser.parse() else {
            return nil
        }
        self = query
    }

    /// Several queries as one, without a list for a single one.
    internal static func all(_ queries: [Query]) -> Query {
        return queries.count == 1 ? queries[0] : .and(queries)
    }

    internal static func any(_ queries: [Query]) -> Query {
        return queries.count == 1 ? queries[0] : .or(queries)
    }
}
