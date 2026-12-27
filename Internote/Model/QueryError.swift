import Foundation

/// What is wrong with the text of a query, and where.
internal struct QueryError: Error, Equatable {
    internal enum Reason: Equatable, Sendable {
        /// Nothing to search for before an operator, after it, or in parentheses.
        case missingTerm
        /// `@` or `#` without a name.
        case missingName
        case missingClosingParenthesis
        case missingOpeningParenthesis
        case missingQuote
        case tooManyParentheses
    }

    internal let reason: Reason
    /// The part of the text the error is about, in UTF-16 units.
    internal let range: NSRange
    /// Whether more text can still make it a query, so there is nothing to complain about while it is typed.
    internal let isUnfinished: Bool

    internal var message: String {
        switch self.reason {
            case .missingTerm:
                return String(localized: "Something to search for is missing here.")
            case .missingName:
                return String(localized: "A name is missing after this sign.")
            case .missingClosingParenthesis:
                return String(localized: "This parenthesis is never closed.")
            case .missingOpeningParenthesis:
                return String(localized: "This parenthesis was never opened.")
            case .missingQuote:
                return String(localized: "The closing quotation mark is missing.")
            case .tooManyParentheses:
                return String(localized: "There are too many parentheses inside each other.")
        }
    }
}
