import IntertextOrg

/// The header the editor hides: a property drawer on the note's first line, the `#+KEY: value` lines, and the blank lines
/// after them. The note list shows the title, and the drawer holds the ID, so neither is text to edit.
internal enum NoteHeader {
    /// The UTF-8 offset where the note's body starts: the end of the header, or 0 without one. A drawer without its `:END:`
    /// is no header.
    internal static func end(of source: String) -> Int {
        // One after blank lines counts too, but those would be hidden with it, so it shows.
        let drawer = FileDrawer.range(in: source).flatMap { $0.lowerBound == 0 ? $0 : nil }
        var end = drawer?.upperBound ?? 0
        for line in SourceLines(source) where line.start >= end {
            let content = line.text
            let isBlank = content.allSatisfy(\.isWhitespace) == true && line.ending.isEmpty == false
            guard Self.isKeyword(content) == true || (end > 0 && isBlank == true) else {
                break
            }
            end = line.end
        }
        return end
    }

    /// Whether a line sets something for the whole note. The start of a block, a transclusion, and what describes the element below,
    /// such as `#+CAPTION:`, belong to the text.
    internal static func isKeyword(_ line: String) -> Bool {
        guard let key = line.prefixMatch(of: /#\+([^\s:]+):/)?.output.1 else {
            return false
        }
        return OrgKeyword.isAffiliated(key: String(key)) == false && key.uppercased() != "TRANSCLUDE"
    }
}
