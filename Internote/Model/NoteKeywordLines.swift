import Foundation
import IntertextText

/// The `#+TITLE:` and `#+FILETAGS:` lines of a note's source, and where its property drawer ends.
///
/// As in org, a line counts anywhere except in a block, such as an example. This is the only reader of both, for lists and the index as well as for
/// changes, so what is shown is always what a change would find.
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
    /// The end of the file's property drawer, or the start without one.
    internal let drawerEnd: Int

    internal init(_ source: String) {
        self.drawerEnd = FileDrawer.range(in: source)?.upperBound ?? 0
        var blocks = OrgBlocks()
        for line in SourceLines(source) where line.bytes.first(where: { $0 != UInt8(ascii: " ") && $0 != UInt8(ascii: "\t") }) == UInt8(ascii: "#") {
            let text = line.text
            if blocks.advance(text) == false, blocks.isInside == false, let match = text.wholeMatch(of: /(?is)(\s*#\+(title|filetags):\s*)(.*?)\s*/) {
                let found = Line(range: line.range, keyword: String(match.1), value: String(match.3), end: line.end)
                if match.2.lowercased() == "title" {
                    self.titles.append(found)
                }
                else {
                    self.fileTags.append(found)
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
