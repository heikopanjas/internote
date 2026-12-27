import Foundation

/// A piece of a query's text.
internal struct QueryToken: Equatable {
    internal enum Kind: Equatable {
        case term(Query)
        case and
        case or
        case not
        case opening
        case closing
    }

    internal let kind: Kind
    /// Where it is in the text, in UTF-16 units.
    internal let range: NSRange

    private static let quotes: Set<Character> = ["\"", "“", "”", "„", "‟", "«", "»"]

    /// The pieces of a text. Signs that no word has, such as a single `&`, are left out, since notes can't be searched for them.
    internal static func tokens(of text: String) throws(QueryError) -> [QueryToken] {
        var tokens: [QueryToken] = []
        var rest = Substring(text)
        while let first = rest.first {
            let start = rest.startIndex
            var kind: Kind?
            switch first {
                case "(":
                    rest.removeFirst()
                    kind = .opening
                case ")":
                    rest.removeFirst()
                    kind = .closing
                case Mention.Kind.context.rawValue, Mention.Kind.tag.rawValue:
                    rest.removeFirst()
                    let name = rest.prefix(while: Mention.isNameCharacter)
                    rest = rest[name.endIndex...]
                    guard name.isEmpty == false else {
                        throw QueryError(reason: .missingName, range: NSRange(start ..< rest.startIndex, in: text), isUnfinished: rest.isEmpty)
                    }
                    let normalized = Mention.normalized(String(name))
                    kind = .term(first == Mention.Kind.context.rawValue ? .context(normalized) : .tag(normalized))
                case _ where Self.quotes.contains(first):
                    rest.removeFirst()
                    guard let end = rest.firstIndex(where: Self.quotes.contains) else {
                        throw QueryError(reason: .missingQuote, range: NSRange(start ..< text.endIndex, in: text), isUnfinished: true)
                    }
                    let phrase = String(rest[..<end])
                    rest = rest[rest.index(after: end)...]
                    kind = Self.isSearchable(phrase) == true ? .term(.phrase(phrase)) : nil
                case _ where first.isWhitespace:
                    rest.removeFirst()
                default:
                    let word = String(rest.prefix { $0.isWhitespace == false && $0 != "(" && $0 != ")" && Self.quotes.contains($0) == false })
                    rest = rest.dropFirst(word.count)
                    kind = Self.kind(of: word)
            }
            if let kind = kind {
                tokens.append(QueryToken(kind: kind, range: NSRange(start ..< rest.startIndex, in: text)))
            }
        }
        return tokens
    }

    /// Whether this place is in quotes, closed or not yet.
    internal static func isInPhrase(at location: Int, of text: NSString) -> Bool {
        return text.substring(to: location).count(where: Self.quotes.contains) % 2 == 1
    }

    private static func kind(of word: String) -> Kind? {
        switch word.lowercased() {
            case "and":
                return .and
            case "or":
                return .or
            case "not":
                return .not
            default:
                return Self.isSearchable(word) == true ? .term(.word(word)) : nil
        }
    }

    /// Whether the index has anything to compare a text with: it knows letters and digits only.
    private static func isSearchable(_ text: String) -> Bool {
        return text.contains { $0.isLetter == true || $0.isNumber == true }
    }
}
