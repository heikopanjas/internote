import Foundation
import IntertextText

/// The `#+TITLE:` and `#+FILETAGS:` lines of a note's source, and where its property drawer ends.
///
/// As in org, a line counts anywhere except in a block, such as an example.
internal struct NoteKeywordLines {
    /// A keyword line: its place in the source, without the line ending, in UTF-8 bytes.
    internal struct Line {
        internal let range: Range<Int>
        /// The keyword as written, with its colon and the white space around it.
        internal let keyword: String
        internal let value: String
        /// Where the next line starts, or the source ends.
        internal let end: Int
    }

    internal private(set) var titles: [Line] = []
    internal private(set) var fileTags: [Line] = []
    /// The end of the property drawer at the start, or the start without one.
    internal private(set) var drawerEnd = 0

    internal init(_ source: String) {
        var isInBlock = false
        var isInDrawer = source.prefix(12).uppercased() == ":PROPERTIES:"
        for line in SourceLines(source) {
            // Most lines are text; only markup is looked at.
            if let first = line.bytes.first(where: { $0 != UInt8(ascii: " ") }), first == UInt8(ascii: "#") || first == UInt8(ascii: ":") {
                let text = line.text
                let markup = text.trimmingCharacters(in: .whitespaces).uppercased()
                if markup.hasPrefix("#+BEGIN_") == true || markup.hasPrefix("#+END_") == true {
                    isInBlock = markup.hasPrefix("#+BEGIN_")
                }
                else if isInBlock == false, let match = text.wholeMatch(of: /(?is)(\s*#\+(title|filetags):\s*)(.*?)\s*/) {
                    let found = Line(range: line.range, keyword: String(match.1), value: String(match.3), end: line.end)
                    if match.2.lowercased() == "title" {
                        self.titles.append(found)
                    }
                    else {
                        self.fileTags.append(found)
                    }
                }
                else if isInDrawer == true, markup == ":END:" {
                    self.drawerEnd = line.end
                    isInDrawer = false
                }
            }
        }
    }

    /// The line ending the source uses, that of its first line; a newline without any.
    internal static func lineEnding(of source: String) -> String {
        var lines = SourceLines(source)
        return lines.next().flatMap { $0.ending.isEmpty == true ? nil : String(decoding: $0.ending, as: UTF8.self) } ?? "\n"
    }

    /// The edit that puts a new line at `offset`, the start of a line or the end of a source without a final newline. It ends like the
    /// source's own lines.
    internal static func insertion(of line: String, at offset: Int, in source: String) -> TextReplacement {
        let ending = Self.lineEnding(of: source)
        let isAfterText = source.utf8.prefix(offset).last.map(SourceLines.isBreak) == false
        return TextReplacement(range: offset ..< offset, text: (isAfterText == true ? ending : "") + line + ending)
    }
}
