import Foundation

/// A structured query for notes, such as `@Home and (#shopping or milk) not "oat milk"`.
///
/// `@name` and `#name` stand for a context and a tag, a word for every word that starts with it, and text in quotes for exactly that text.
/// Terms side by side must all match. `not` binds before `and`, and `and` before `or`, in capitals or not; in quotes they are ordinary
/// words.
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

    /// The query of a text that is still being typed: of its finished part, so notes don't come and go with every operator. Open parentheses
    /// count as closed, and letters at the end that may become an operator, as in `milk an`, don't count before a space follows.
    internal static func whileTyping(_ text: String) throws(QueryError) -> Query? {
        var text = text.replacing(/\s(?:a|an|o|n|no)$/.ignoresCase(), with: "")
        while let error = Self.error(in: text), error.isUnfinished == true {
            switch error.reason {
                case .missingClosingParenthesis:
                    text.append(")")
                case .missingTerm:
                    // Without the operators and parentheses that wait for it.
                    let waiting: [QueryToken.Kind] = [.and, .or, .not, .opening]
                    let last = try QueryToken.tokens(of: text).last { waiting.contains($0.kind) == false }
                    text = (text as NSString).substring(to: last?.range.upperBound ?? 0)
                case .missingName, .missingQuote, .missingOpeningParenthesis, .tooManyParentheses:
                    text = (text as NSString).substring(to: error.range.location)
            }
        }
        return try Query(text)
    }

    /// What keeps a text from being a query; nil for one, and for a text with nothing to search for.
    internal static func error(in text: String) -> QueryError? {
        do {
            _ = try Query(text)
            return nil
        }
        catch {
            return error
        }
    }

    /// Several queries as one, without a list for a single one.
    internal static func all(_ queries: [Query]) -> Query {
        return queries.count == 1 ? queries[0] : .and(queries)
    }

    internal static func any(_ queries: [Query]) -> Query {
        return queries.count == 1 ? queries[0] : .or(queries)
    }
}
