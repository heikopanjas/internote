import Foundation
import IntertextText

/// Reads and changes a note's `#+FILETAGS:` lines, which hold its contexts and tags: `:@Recipes:german:`, or `@Recipes german`, since org splits them at
/// white space as well. A change leaves the other tags of the line as they are written, also those Internote would write differently.
internal enum NoteFileTags {
    /// The contexts and tags of the lines, in order.
    internal static func mentions(in source: String) -> [Mention] {
        return NoteKeywordLines(source).fileTags.flatMap(Self.mentions(of:))
    }

    /// The value for these contexts and tags, contexts first.
    internal static func value(_ mentions: [Mention]) -> String {
        return Self.value(ofTags: mentions.map(\.orgTag))
    }

    private static func value(ofTags tags: [String]) -> String {
        let sorted = Mention.Kind.allCases.flatMap { kind in tags.filter { Mention(orgTag: $0).kind == kind } }
        return ":" + sorted.joined(separator: ":") + ":"
    }

    /// The edits that add a context or a tag, to the last line or in a new one after the first title, else after the property
    /// drawer; none when the note has it.
    internal static func adding(_ mention: Mention, to source: String) -> [TextReplacement] {
        let lines = NoteKeywordLines(source)
        if lines.fileTags.flatMap(Self.mentions(of:)).contains(where: mention.isSame) == true {
            return []
        }
        if let line = lines.fileTags.last {
            return [Self.replacement(of: line, with: Self.tags(of: line) + [mention.orgTag])]
        }
        return [NoteKeywordLines.insertion(of: "#+FILETAGS: \(Self.value([mention]))", at: lines.titles.first?.end ?? lines.drawerEnd, in: source)]
    }

    /// The edits that take a context or a tag out, whatever its case; a line left without any goes.
    internal static func removing(_ mention: Mention, from source: String) -> [TextReplacement] {
        return NoteKeywordLines(source).fileTags.filter { Self.mentions(of: $0).contains(where: mention.isSame) }.map { line in
            let rest = Self.tags(of: line).filter { mention.isSame(as: Mention(orgTag: $0)) == false }
            return rest.isEmpty == true ? TextReplacement(range: line.range.lowerBound ..< line.end, text: "") : Self.replacement(of: line, with: rest)
        }
    }

    private static func mentions(of line: NoteKeywordLines.Line) -> [Mention] {
        return Self.tags(of: line).map(Mention.init(orgTag:))
    }

    private static func tags(of line: NoteKeywordLines.Line) -> [String] {
        return line.value.split { $0 == ":" || $0.isWhitespace == true }.map(String.init)
    }

    private static func replacement(of line: NoteKeywordLines.Line, with tags: [String]) -> TextReplacement {
        return TextReplacement(range: line.range, text: line.keyword.trimmingCharacters(in: .whitespaces) + " " + Self.value(ofTags: tags))
    }
}
