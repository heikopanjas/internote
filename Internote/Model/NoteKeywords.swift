import Foundation
import IntertextText

/// Reads and changes the lines in a note's header that only Internote understands, such as `#+INTERNOTE_SHARING: private`. What Emacs and
/// Org understand has its place in the property drawer instead. Names are the same whatever their case, as in org.
internal enum NoteKeywords {
    /// What the names of Internote's own keywords start with.
    internal static let prefix = "INTERNOTE_"

    /// A keyword line: places in the source are in UTF-8 bytes.
    private struct Line {
        let name: String
        let value: String
        let valueRange: Range<Int>
        /// Whether there is white space before the value.
        let isPadded: Bool
        let start: Int
        /// Where the next line starts, or the source ends.
        let end: Int
    }

    /// Every value the note has for a keyword, in order; mostly one or none.
    internal static func values(of name: String, in source: String) -> [String] {
        return Self.lines(of: name, in: source).map(\.value)
    }

    /// The edits that give the note this value, or take the keyword out for nil; none when nothing changes. A repeated keyword is left
    /// with one line. A new line goes below the header's last one.
    internal static func setting(_ name: String, to value: String?, in source: String) -> [TextReplacement] {
        let lines = Self.lines(of: name, in: source)
        guard let value = value else {
            return lines.map(Self.removal(of:))
        }
        guard let last = lines.last else {
            return [NoteKeywordLines.insertion(of: Self.line(name, value), at: Self.header(of: source).end, in: source)]
        }
        let change = last.value == value ? [] : [TextReplacement(range: last.valueRange, text: last.isPadded == true ? value : " " + value)]
        return lines.dropLast().map(Self.removal(of:)) + change
    }

    internal static func line(_ name: String, _ value: String) -> String {
        return "#+\(name): \(value)"
    }

    /// A text without Internote's own keywords at its start, where they would count for a note made from it.
    internal static func removingOwn(from text: String) -> String {
        var bytes = Array(text.utf8)
        for line in Self.header(of: text).lines.reversed() where line.name.uppercased().hasPrefix(Self.prefix) == true {
            bytes.removeSubrange(line.start ..< line.end)
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    private static func removal(of line: Line) -> TextReplacement {
        return TextReplacement(range: line.start ..< line.end, text: "")
    }

    private static func lines(of name: String, in source: String) -> [Line] {
        return Self.header(of: source).lines.filter { $0.name.uppercased() == name.uppercased() }
    }

    /// The keyword lines at the start of the source, and where the last one of them or the property drawer ends.
    ///
    /// This reads more than the header the editor hides, since a keyword can protect a note: also below comments, and below a drawer that
    /// isn't finished or isn't on the first line. The first line of the text ends it, so what a text says never counts.
    private static func header(of source: String) -> (lines: [Line], end: Int) {
        var lines: [Line] = []
        var headerEnd = 0
        var isInDrawer = false
        var offset = 0
        let bytes = source.utf8
        var index = bytes.startIndex
        while index < bytes.endIndex {
            let newline = bytes[index...].firstIndex(of: UInt8(ascii: "\n"))
            let ended = bytes[index ..< (newline ?? bytes.endIndex)]
            let end = offset + ended.count + (newline == nil ? 0 : 1)
            // The carriage return of a CRLF line ending is no part of the line.
            let text = String(decoding: ended.last == UInt8(ascii: "\r") ? ended.dropLast() : ended, as: UTF8.self)
            let markup = text.trimmingCharacters(in: .whitespaces)
            if NoteHeader.isKeyword(markup) == true, let match = text.wholeMatch(of: /\s*#\+([^\s:]+):(\s*)(.*?)\s*/) {
                let start = offset + text.utf8.distance(from: text.startIndex, to: match.3.startIndex)
                let range = start ..< start + match.3.utf8.count
                lines.append(Line(name: String(match.1), value: String(match.3), valueRange: range, isPadded: match.2.isEmpty == false, start: offset, end: end))
                headerEnd = end
                isInDrawer = false
            }
            else if markup.uppercased() == ":PROPERTIES:" {
                isInDrawer = true
            }
            else if isInDrawer == true, markup.hasPrefix(":") == true {
                if markup.uppercased() == ":END:" {
                    headerEnd = end
                    isInDrawer = false
                }
            }
            else if markup.isEmpty == false, markup != "#", markup.hasPrefix("# ") == false {
                break
            }
            offset = end
            index = newline.map { bytes.index(after: $0) } ?? bytes.endIndex
        }
        return (lines, headerEnd)
    }
}
