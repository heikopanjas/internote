import Foundation
import IntertextText

/// Reads and changes the properties of a whole note, which are lines such as `:CREATED:  [2026-12-20 Sun 15:27]` in the property
/// drawer at its start. Names are the same whatever their case, as in org.
internal enum NoteProperties {
    /// A property line: places in the source are in UTF-8 bytes.
    private struct Line {
        let name: String
        let value: String
        let valueRange: Range<Int>
        /// Whether there is white space before the value. Org needs it.
        let isPadded: Bool
        let start: Int
        /// Where the next line starts, or the source ends.
        let end: Int
    }

    /// Every value the note has for a property, in order; mostly one or none.
    internal static func values(of name: String, in source: String) -> [String] {
        return Self.lines(of: name, in: source).map(\.value)
    }

    /// The edits that give the note this value, or take the property out for nil; none when nothing changes. A repeated property is
    /// left with one line. A new line goes to the end of the drawer, or into a new drawer.
    internal static func setting(_ name: String, to value: String?, in source: String) -> [TextReplacement] {
        let lines = Self.lines(of: name, in: source)
        guard let value = value else {
            return lines.map(Self.removal(of:))
        }
        if let last = lines.last {
            let change = last.value == value ? [] : [TextReplacement(range: last.valueRange, text: last.isPadded == true ? value : " " + value)]
            return lines.dropLast().map(Self.removal(of:)) + change
        }
        let ending = NoteKeywordLines.lineEnding(of: source)
        let line = Self.line(name, value) + ending
        if let end = Self.header(of: source).drawerEnd {
            return [TextReplacement(range: end ..< end, text: line)]
        }
        return [TextReplacement(range: 0 ..< 0, text: ":PROPERTIES:" + ending + line + ":END:" + ending)]
    }

    /// A property line as Emacs writes it, with the values below each other.
    internal static func line(_ name: String, _ value: String) -> String {
        return ":\(name):".padding(toLength: max(name.count + 2, 10), withPad: " ", startingAt: 0) + " " + value
    }

    private static func removal(of line: Line) -> TextReplacement {
        return TextReplacement(range: line.start ..< line.end, text: "")
    }

    private static func lines(of name: String, in source: String) -> [Line] {
        return Self.header(of: source).lines.filter { $0.name.uppercased() == name.uppercased() }
    }

    /// The property lines at the start of the source, and where the first drawer's `:END:` line starts.
    ///
    /// This reads more than Emacs does, since a property can protect a note: also a drawer that isn't finished, one below blank lines or
    /// comments, one below another drawer, as when a new one was put on top of it, and a value without a space before it.
    private static func header(of source: String) -> (lines: [Line], drawerEnd: Int?) {
        var lines: [Line] = []
        var drawerEnd: Int?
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
            let markup = text.trimmingCharacters(in: .whitespaces).uppercased()
            if isInDrawer == true, markup == ":END:" {
                drawerEnd = drawerEnd ?? offset
                isInDrawer = false
            }
            else if isInDrawer == true, let match = text.wholeMatch(of: /\s*:([^\s:]+):(\s*)(.*?)\s*/) {
                let start = offset + text.utf8.distance(from: text.startIndex, to: match.3.startIndex)
                let range = start ..< start + match.3.utf8.count
                lines.append(Line(name: String(match.1), value: String(match.3), valueRange: range, isPadded: match.2.isEmpty == false, start: offset, end: end))
            }
            else if isInDrawer == false, markup == ":PROPERTIES:" {
                isInDrawer = true
            }
            else if isInDrawer == true || (markup.isEmpty == false && markup != "#" && markup.hasPrefix("# ") == false) {
                break
            }
            offset = end
            index = newline.map { bytes.index(after: $0) } ?? bytes.endIndex
        }
        return (lines, drawerEnd)
    }
}
