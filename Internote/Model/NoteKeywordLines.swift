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
        var offset = 0
        for ended in source.utf8.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false) {
            let end = min(offset + ended.count + 1, source.utf8.count)
            // The carriage return of a CRLF line ending is no part of the line.
            let bytes = ended.last == UInt8(ascii: "\r") ? ended.dropLast() : ended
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
            offset += ended.count + 1
        }
    }

    /// The line ending the source uses, that of its first line; a newline without any.
    internal static func lineEnding(of source: String) -> String {
        let bytes = source.utf8
        guard let newline = bytes.firstIndex(of: UInt8(ascii: "\n")), newline > bytes.startIndex else {
            return "\n"
        }
        return bytes[bytes.index(before: newline)] == UInt8(ascii: "\r") ? "\r\n" : "\n"
    }

    /// The edit that puts a new line at `offset`, the start of a line or the end of a source without a final newline. It ends like the
    /// source's own lines.
    internal static func insertion(of line: String, at offset: Int, in source: String) -> TextReplacement {
        let ending = Self.lineEnding(of: source)
        let isAfterText = offset > 0 && Array(source.utf8)[offset - 1] != UInt8(ascii: "\n")
        return TextReplacement(range: offset ..< offset, text: (isAfterText == true ? ending : "") + line + ending)
    }
}
