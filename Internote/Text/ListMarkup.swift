/// The markup at the start of a list item: indentation, a bullet or number, and an optional checkbox.
///
/// On German keyboards `[` and `]` are Option-5 and Option-6, and Option-Space types a no-break space (U+00A0), so a
/// checkbox typed quickly often ends in one. Org, Emacs included, only takes spaces and tabs around list markup, so such an
/// item has no checkbox. No-break spaces in that markup become plain spaces as they are typed or saved; elsewhere they stay.
internal enum ListMarkup {
    internal static let noBreakSpace = "\u{00A0}"

    /// Whether text from the start of a line up to the caret is all list markup so far, such as `- `, `  1. [`, or `+ [ ]`,
    /// so a space typed there belongs to it. A heading's stars count too.
    internal static func isMarkup(_ lineBeforeCaret: String) -> Bool {
        return lineBeforeCaret.wholeMatch(of: /[ \t]*(?:[-+*]+|\d+[.)])[ \t\u{00A0}]*(?:\[[ xX\-\u{00A0}]?\]?[ \t\u{00A0}]*)?/) != nil
    }

    /// The text with the no-break spaces in every line's list markup turned into spaces.
    internal static func normalized(_ text: String) -> String {
        guard text.contains(Self.noBreakSpace) == true else {
            return text
        }
        return SourceLines(text).map { source in
            let line = source.text
            let ending = String(decoding: source.ending, as: UTF8.self)
            guard let markup = line.prefixMatch(of: /[ \t]*(?:[-+*]+|\d+[.)])[ \t\u{00A0}]+(?:\[[ xX\-\u{00A0}]\][ \t\u{00A0}]*)?/) else {
                return line + ending
            }
            return markup.output.replacingOccurrences(of: Self.noBreakSpace, with: " ") + line[markup.range.upperBound...] + ending
        }.joined()
    }
}
