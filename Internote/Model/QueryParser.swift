import Foundation

/// Reads the text of a query. Each kind of operator has a method of its own, from the one that binds last to the terms.
internal struct QueryParser {
    /// More than anyone types, and few enough for the call stack and for SQLite.
    private static let maximumDepth = 50

    private let text: String
    private var tokens: ArraySlice<QueryToken> = []
    /// How many parentheses are open.
    private var depth = 0

    internal init(_ text: String) {
        self.text = text
    }

    /// The query, or nil for a text with nothing to search for.
    internal mutating func parse() throws(QueryError) -> Query? {
        self.tokens = ArraySlice(try QueryToken.tokens(of: self.text))
        guard self.tokens.isEmpty == false else {
            return nil
        }
        let query = try self.alternatives()
        if let rest = self.tokens.first {
            // Only a parenthesis ends a query early.
            throw QueryError(reason: .missingOpeningParenthesis, range: rest.range, isUnfinished: false)
        }
        return query
    }

    /// `a or b`
    private mutating func alternatives() throws(QueryError) -> Query {
        var queries = [try self.conditions()]
        while self.take(.or) != nil {
            queries.append(try self.conditions())
        }
        return .any(queries)
    }

    /// `a and b`, and `a b`
    private mutating func conditions() throws(QueryError) -> Query {
        var queries = [try self.condition()]
        while let next = self.tokens.first, next.kind != .or, next.kind != .closing {
            _ = self.take(.and)
            queries.append(try self.condition())
        }
        return .all(queries)
    }

    /// `not a`; two of them cancel each other out.
    private mutating func condition() throws(QueryError) -> Query {
        var isNegated = false
        while self.take(.not) != nil {
            isNegated.toggle()
        }
        let query = try self.term()
        return isNegated == true ? .not(query) : query
    }

    /// A name, a word, a phrase, or a query in parentheses.
    private mutating func term() throws(QueryError) -> Query {
        guard let token = self.tokens.popFirst() else {
            throw self.missingTerm(at: NSRange(location: (self.text as NSString).length, length: 0), isUnfinished: true)
        }
        switch token.kind {
            case .term(let query):
                return query
            case .opening:
                return try self.parentheses(from: token)
            case .and, .or, .not, .closing:
                throw self.missingTerm(at: token.range, isUnfinished: false)
        }
    }

    private mutating func parentheses(from opening: QueryToken) throws(QueryError) -> Query {
        guard self.depth < Self.maximumDepth else {
            throw QueryError(reason: .tooManyParentheses, range: opening.range, isUnfinished: false)
        }
        self.depth += 1
        let query = try self.alternatives()
        guard self.take(.closing) != nil else {
            throw QueryError(reason: .missingClosingParenthesis, range: opening.range, isUnfinished: true)
        }
        self.depth -= 1
        return query
    }

    private func missingTerm(at range: NSRange, isUnfinished: Bool) -> QueryError {
        return QueryError(reason: .missingTerm, range: range, isUnfinished: isUnfinished)
    }

    /// The next piece when it is of this kind.
    private mutating func take(_ kind: QueryToken.Kind) -> QueryToken? {
        return self.tokens.first?.kind == kind ? self.tokens.popFirst() : nil
    }
}
