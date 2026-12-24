import Foundation
import IntertextText

/// The `#+TITLE:` and `#+FILETAGS:` lines of a note's source, and where its property drawer ends.
///
/// As in org, a line counts anywhere except in a block, such as an example.
internal struct NoteKeywordLines {
    /// A keyword line: its place in the source, without the newline, in UTF-8 bytes.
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
        var offset = 0
        for bytes in source.utf8.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false) {
            let end = min(offset + bytes.count + 1, source.utf8.count)
            // Most lines are text; only markup is looked at.
            if let first = bytes.first(where: { $0 != UInt8(ascii: " ") }), first == UInt8(ascii: "#") || first == UInt8(ascii: ":") {
                let line = String(decoding: bytes, as: UTF8.self)
                let markup = line.trimmingCharacters(in: .whitespaces).uppercased()
                if markup.hasPrefix("#+BEGIN_") == true || markup.hasPrefix("#+END_") == true {
                    isInBlock = markup.hasPrefix("#+BEGIN_")
                }
                else if isInBlock == false, let match = line.wholeMatch(of: /(?i)(\s*#\+(title|filetags):\s*)(.*?)\s*/) {
                    let found = Line(range: offset ..< offset + bytes.count, keyword: String(match.1), value: String(match.3), end: end)
                    if match.2.lowercased() == "title" {
                        self.titles.append(found)
                    }
                    else {
                        self.fileTags.append(found)
                    }
                }
                else if isInDrawer == true, markup == ":END:" {
                    self.drawerEnd = end
                    isInDrawer = false
                }
            }
            offset += bytes.count + 1
        }
    }

    /// The edit that puts a new line at `offset`, the start of a line or the end of a source without a final newline.
    internal static func insertion(of line: String, at offset: Int, in source: String) -> TextReplacement {
        let isAfterText = offset > 0 && Array(source.utf8)[offset - 1] != UInt8(ascii: "\n")
        return TextReplacement(range: offset ..< offset, text: (isAfterText == true ? "\n" : "") + line + "\n")
    }
}
