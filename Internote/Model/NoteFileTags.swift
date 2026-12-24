import Foundation
import IntertextText

/// Reads and changes a note's `#+FILETAGS:` lines, which hold its contexts and tags: `:@Recipes:german:`.
internal enum NoteFileTags {
    /// The contexts and tags of the lines, in order.
    internal static func mentions(in source: String) -> [Mention] {
        return NoteKeywordLines(source).fileTags.flatMap(Self.mentions(of:))
    }

    /// The value for these contexts and tags, contexts first.
    internal static func value(_ mentions: [Mention]) -> String {
        let sorted = Mention.Kind.allCases.flatMap { kind in mentions.filter { $0.kind == kind } }
        return ":" + sorted.map(\.orgTag).joined(separator: ":") + ":"
    }

    /// The edits that add a context or a tag, to the last line or in a new one after the first title, else after the property
    /// drawer; none when the note has it.
    internal static func adding(_ mention: Mention, to source: String) -> [TextReplacement] {
        let lines = NoteKeywordLines(source)
        if lines.fileTags.flatMap(Self.mentions(of:)).contains(where: mention.isSame) == true {
            return []
        }
        if let line = lines.fileTags.last {
            return [Self.replacement(of: line, with: Self.mentions(of: line) + [mention])]
        }
        return [NoteKeywordLines.insertion(of: "#+FILETAGS: \(Self.value([mention]))", at: lines.titles.first?.end ?? lines.drawerEnd, in: source)]
    }

    /// The edits that take a context or a tag out, whatever its case; a line left without any goes.
    internal static func removing(_ mention: Mention, from source: String) -> [TextReplacement] {
        return NoteKeywordLines(source).fileTags.filter { Self.mentions(of: $0).contains(where: mention.isSame) }.map { line in
            let rest = Self.mentions(of: line).filter { mention.isSame(as: $0) == false }
            return rest.isEmpty == true ? TextReplacement(range: line.range.lowerBound ..< line.end, text: "") : Self.replacement(of: line, with: rest)
        }
    }

    private static func mentions(of line: NoteKeywordLines.Line) -> [Mention] {
        return line.value.split { $0 == ":" || $0.isWhitespace == true }.map { Mention(orgTag: String($0)) }
    }

    private static func replacement(of line: NoteKeywordLines.Line, with mentions: [Mention]) -> TextReplacement {
        return TextReplacement(range: line.range, text: line.keyword.trimmingCharacters(in: .whitespaces) + " " + Self.value(mentions))
    }
}
