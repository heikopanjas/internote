import Foundation

/// A line of org source as the outline sees it.
internal struct OutlineLine {
    internal enum Kind: Equatable {
        case blank
        case heading(level: Int)
        /// With the column of the bullet, and its number, if it has one, as in `1.` or `1. [@1]`.
        case item(column: Int, number: NSRange?)
        case text(column: Int)
        /// `#+begin_` or `#+end_` with the block's name in lowercase, such as `src`.
        case blockBorder(column: Int, isStart: Bool, name: String)
    }

    internal let kind: Kind
    internal let start: Int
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
            return OutlineLine(kind: Self.kind(of: match, in: text), start: match.range.location, end: match.range.upperBound)
        }
    }

    private static func kind(of match: NSTextCheckingResult, in text: NSString) -> Kind {
        let stars = match.range(at: 1)
        guard stars.location == NSNotFound else {
            return .heading(level: stars.length)
        }
        guard match.range(at: 3).location == NSNotFound else {
            return .blank
        }
        // As in Emacs, a tab goes on to the next multiple of eight.
        var column = 0
        for place in match.range(at: 2).location ..< match.range(at: 2).upperBound {
            column = text.character(at: place) == 0x09 ? (column / 8 + 1) * 8 : column + 1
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
        let number = match.range(at: 5)
        return .item(column: column, number: number.location == NSNotFound ? nil : number)
    }
}
