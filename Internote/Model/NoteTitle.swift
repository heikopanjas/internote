import Foundation
import IntertextText

/// Changes a note's title, its `#+TITLE:` line.
internal enum NoteTitle {
    /// The title as the source can hold it: one line without white space around it.
    internal static func normalized(_ title: String) -> String {
        return title.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }

    /// The title as the source has it, in the last title line; nil without one, or an empty one.
    internal static func title(in source: String) -> String? {
        let title = NoteKeywordLines(source).titles.last.map { Self.normalized($0.value) }
        return title?.isEmpty == false ? title : nil
    }

    /// The edits that give the note this title, in its last title line, which is the one that counts, or in a new one after the
    /// property drawer. Without a title the line stays, empty, so the header keeps its place while a title is typed anew.
    internal static func setting(_ title: String, in source: String) -> [TextReplacement] {
        let title = Self.normalized(title)
        let lines = NoteKeywordLines(source)
        guard let line = lines.titles.last else {
            return title.isEmpty == true ? [] : [NoteKeywordLines.insertion(of: "#+TITLE: \(title)", at: lines.drawerEnd, in: source)]
        }
        let keyword = line.keyword.trimmingCharacters(in: .whitespaces)
        return line.value == title ? [] : [TextReplacement(range: line.range, text: title.isEmpty == true ? keyword : "\(keyword) \(title)")]
    }
}
