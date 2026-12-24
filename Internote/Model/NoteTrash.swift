import Foundation
import IntertextText

/// The special context of deleted notes. A deleted note keeps its file and gets `@Trash` at the end of its `#+TITLE:`, so it is
/// listed under that context only; Emacs and other apps see an ordinary note.
internal enum NoteTrash {
    internal static let name = "Trash"
    internal static let key = Mention.key(NoteTrash.name)

    /// The edit that puts a note into the Trash. `title` is the source's `#+TITLE:`, nil without one; the note then gets one
    /// with the title it is shown under.
    internal static func marking(_ source: String, title: String?, shownTitle: String) -> TextReplacement {
        let title = (title ?? "").trimmingCharacters(in: .whitespaces)
        var titleEnd: Int?
        var drawerEnd = 0
        var isInDrawer = false
        var offset = 0
        for (index, bytes) in source.utf8.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false).enumerated() {
            let line = String(decoding: bytes, as: UTF8.self)
            let keyword = line.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if index == 0 {
                isInDrawer = keyword == ":PROPERTIES:"
            }
            if isInDrawer == true, keyword == ":END:" {
                isInDrawer = false
                drawerEnd = min(offset + bytes.count + 1, source.utf8.count)
            }
            // The last title line counts, as for the parser.
            if let match = line.wholeMatch(of: /(?i)(#\+title:\s*(.*?))\s*/), match.2 == title {
                titleEnd = offset + match.1.utf8.count
            }
            offset += bytes.count + 1
        }
        if let titleEnd = titleEnd {
            let text = title.isEmpty == true ? "\(shownTitle) @\(Self.name)" : "@\(Self.name)"
            let isAfterSpace = Array(source.utf8)[titleEnd - 1] == UInt8(ascii: " ")
            return TextReplacement(range: titleEnd ..< titleEnd, text: isAfterSpace == true ? text : " " + text)
        }
        let isAfterText = drawerEnd > 0 && Array(source.utf8)[drawerEnd - 1] != UInt8(ascii: "\n")
        return TextReplacement(range: drawerEnd ..< drawerEnd, text: (isAfterText == true ? "\n" : "") + "#+TITLE: \(shownTitle) @\(Self.name)\n")
    }

    /// The edits that take a note out of the Trash: every `@Trash`, whatever its case, goes with the spaces before it.
    internal static func unmarking(_ source: String) -> [TextReplacement] {
        return Mention.all(in: source).filter { $0.kind == .context && Mention.key($0.name) == Self.key }.map { mention in
            let before = source[..<mention.range.lowerBound]
            let spaces = before.reversed().prefix { $0 == " " }.count
            let end = source.utf8.distance(from: source.startIndex, to: mention.range.upperBound)
            return TextReplacement(range: before.utf8.count - spaces ..< end, text: "")
        }
    }
}
