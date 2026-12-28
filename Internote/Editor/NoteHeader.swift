import IntertextOrg

/// The header the editor hides: a property drawer on the note's first line, the `#+KEY: value` lines, and the blank lines
/// after them. The note list shows the title, and the drawer holds the ID, so neither is text to edit.
internal enum NoteHeader {
    /// The UTF-8 offset where the note's body starts: the end of the header, or 0 without one. A drawer without its `:END:`
    /// is no header.
    internal static func end(of source: String) -> Int {
        var end = 0
        var offset = 0
        var isInDrawer = false
        var hasHeader = false
        let total = source.utf8.count
        for (index, line) in source.utf8.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false).enumerated() {
            let next = min(offset + line.count + 1, total)
            let content = String(decoding: line, as: UTF8.self)
            let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if index == 0, trimmed == ":PROPERTIES:" {
                isInDrawer = true
            }
            else if isInDrawer == true {
                isInDrawer = trimmed != ":END:"
                hasHeader = isInDrawer == false
                end = isInDrawer == true ? end : next
            }
            else if Self.isKeyword(content) == true || (hasHeader == true && trimmed.isEmpty == true && next > offset + line.count) {
                hasHeader = true
                end = next
            }
            else {
                break
            }
            offset = next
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
