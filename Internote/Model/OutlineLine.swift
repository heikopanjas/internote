import Foundation

/// A line of org source as the outline sees it.
internal struct OutlineLine {
    internal enum Kind: Equatable {
        case blank
        case heading(level: Int)
        /// With the column and the place of the bullet or number, as in `-`, `1.`, or `1. [@1]`.
        case item(column: Int, bullet: NSRange, isNumbered: Bool)
        case text(column: Int)
        /// `#+begin_` or `#+end_` with the block's name in lowercase, such as `src`.
        case blockBorder(column: Int, isStart: Bool, name: String)
    }

    internal let kind: Kind
    internal let start: Int
    /// After the indentation.
    internal let textStart: Int
    /// Without the line break.
    internal let end: Int

    /// Every line, with its stars, or its indentation and then nothing, a bullet or number, or a block's keyword. The counter after a number, which sets
    /// what the list counts from there on, belongs to the place and not to the item, so it is part of the number. One pattern for the whole
    /// text, since a note is read again for every move.
    private static let pattern = try? NSRegularExpression(
        pattern: #"^(?:(\*+)(?= |\r?$)|([ \t]*)(?:(\r?$)|([-+*]|(\d+[.)](?:[ \t]+\[@[^\]\n]*\])?))(?=[ \t]|\r?$)|#\+(begin|end)_(\w+)|))[^\r\n]*"#,
        options: [.anchorsMatchLines, .useUnixLineSeparators, .caseInsensitive])

    internal static func lines(of text: NSString) -> [OutlineLine] {
        return [Self.pattern].compactMap { $0 }.flatMap { $0.matches(in: text as String, range: NSRange(location: 0, length: text.length)) }.map { match in
            return OutlineLine(
                kind: Self.kind(of: match, in: text), start: match.range.location, textStart: match.range.location + Self.indentation(of: match), end: match.range.upperBound)
        }
    }

    /// The length of the white space at the start; a heading has none, and no such part in its match.
    private static func indentation(of match: NSTextCheckingResult) -> Int {
        let range = match.range(at: 2)
        return range.location == NSNotFound ? 0 : range.length
    }

    private static func kind(of match: NSTextCheckingResult, in text: NSString) -> Kind {
        let stars = match.range(at: 1)
        guard stars.location == NSNotFound else {
            return .heading(level: stars.length)
        }
        guard match.range(at: 3).location == NSNotFound else {
            return .blank
        }
        var column = 0
        for place in match.range(at: 2).location ..< match.range(at: 2).upperBound {
            column = Self.column(after: text.character(at: place), at: column)
        }
        let bullet = match.range(at: 4)
        // A star at the start of a line is no bullet.
        guard bullet.location != NSNotFound, column > 0 || text.character(at: bullet.location) != 0x2A else {
            guard match.range(at: 6).location != NSNotFound else {
                return .text(column: column)
            }
            let isStart = match.range(at: 6).length == ("begin" as NSString).length
            return .blockBorder(column: column, isStart: isStart, name: text.substring(with: match.range(at: 7)).lowercased())
        }
        return .item(column: column, bullet: bullet, isNumbered: match.range(at: 5).location != NSNotFound)
    }

    /// The column after a space, or after a tab, which goes on to the next multiple of eight, as in Emacs.
    internal static func column(after space: UInt16, at column: Int) -> Int {
        return space == 0x09 ? (column / 8 + 1) * 8 : column + 1
    }

    /// Whether a line is a keyword, a comment, of a table, of fixed width, or of a drawer, so not text that org formats.
    internal static func isMarkup(_ line: String) -> Bool {
        return line.prefixMatch(of: /[ \t]*(?:#\+|#(?:\s|$)|:(?:\s|[\w@-]+:)|\|)/) != nil
    }

    /// How far in the text starts.
    internal var column: Int {
        if case .heading = self.kind {
            return 0
        }
        return self.kind.level
    }
}
