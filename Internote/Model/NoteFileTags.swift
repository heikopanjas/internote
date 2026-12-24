import Foundation
import IntertextText

/// Reads and changes a note's `#+FILETAGS:` lines, which hold its contexts and tags: `:@Recipes:german:`.
internal enum NoteFileTags {
    /// A `#+FILETAGS:` line: its place in the source, without the newline, in UTF-8 bytes.
    private struct Line {
        let range: Range<Int>
        /// The keyword as written, up to the value.
        let keyword: String
        let mentions: [Mention]
    }

    /// The contexts and tags of the lines, in order.
    internal static func mentions(in source: String) -> [Mention] {
        return Self.lines(in: source).lines.flatMap(\.mentions)
    }

    /// The value for these contexts and tags, contexts first.
    internal static func value(_ mentions: [Mention]) -> String {
        let sorted = Mention.Kind.allCases.flatMap { kind in mentions.filter { $0.kind == kind } }
        return ":" + sorted.map(\.orgTag).joined(separator: ":") + ":"
    }

    /// The edits that add a context or a tag, to the last line or in a new one after the title; none when the note has it.
    internal static func adding(_ mention: Mention, to source: String) -> [TextReplacement] {
        let found = Self.lines(in: source)
        if found.lines.contains(where: { $0.mentions.contains { $0.isSame(as: mention) } }) == true {
            return []
        }
        if let line = found.lines.last {
            return [TextReplacement(range: line.range, text: line.keyword + Self.value(line.mentions + [mention]))]
        }
        let isAfterText = found.insertion > 0 && Array(source.utf8)[found.insertion - 1] != UInt8(ascii: "\n")
        return [TextReplacement(range: found.insertion ..< found.insertion, text: (isAfterText == true ? "\n" : "") + "#+FILETAGS: \(Self.value([mention]))\n")]
    }

    /// The edits that take a context or a tag out, whatever its case; a line left without any goes.
    internal static func removing(_ mention: Mention, from source: String) -> [TextReplacement] {
        return Self.lines(in: source).lines.filter { $0.mentions.contains { $0.isSame(as: mention) } }.map { line in
            let rest = line.mentions.filter { $0.isSame(as: mention) == false }
            if rest.isEmpty == true {
                return TextReplacement(range: line.range.lowerBound ..< min(line.range.upperBound + 1, source.utf8.count), text: "")
            }
            return TextReplacement(range: line.range, text: line.keyword + Self.value(rest))
        }
    }

    /// The lines, and where a new one goes: after the first title, else after the property drawer at the start, else at the
    /// start. As in org, a line counts anywhere except in a block, such as an example.
    private static func lines(in source: String) -> (lines: [Line], insertion: Int) {
        var lines: [Line] = []
        var titleEnd: Int?
        var drawerEnd: Int?
        var isInBlock = false
        var offset = 0
        let hasDrawer = source.prefix(12).uppercased() == ":PROPERTIES:"
        for bytes in source.utf8.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false) {
            let end = min(offset + bytes.count + 1, source.utf8.count)
            // Most lines are text; only markup is looked at.
            if let first = bytes.first(where: { $0 != UInt8(ascii: " ") }), first == UInt8(ascii: "#") || first == UInt8(ascii: ":") {
                let line = String(decoding: bytes, as: UTF8.self)
                let markup = line.trimmingCharacters(in: .whitespaces).uppercased()
                if markup.hasPrefix("#+BEGIN_") == true || markup.hasPrefix("#+END_") == true {
                    isInBlock = markup.hasPrefix("#+BEGIN_")
                }
                else if isInBlock == false, let match = line.wholeMatch(of: /(?i)(\s*#\+filetags:)(.*)/) {
                    let tags = match.2.split(whereSeparator: { $0 == ":" || $0.isWhitespace == true }).map { Mention(orgTag: String($0)) }
                    lines.append(Line(range: offset ..< offset + bytes.count, keyword: match.1 + " ", mentions: tags))
                }
                else if isInBlock == false, markup.hasPrefix("#+TITLE:") == true {
                    titleEnd = titleEnd ?? end
                }
                else if hasDrawer == true, markup == ":END:" {
                    drawerEnd = drawerEnd ?? end
                }
            }
            offset += bytes.count + 1
        }
        return (lines, titleEnd ?? drawerEnd ?? 0)
    }
}
