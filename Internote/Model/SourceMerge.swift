import IntertextHost
import IntertextText

/// An edit of a text, made to fit the text that it has become meanwhile, such as with the ID that a note got.
internal struct SourceMerge {
    /// The same edit in the newer text; nil when nothing is left of it.
    internal let edit: TextReplacement?
    /// Whether the edit was in the very part that changed, so there is no telling where it belongs. Nothing is taken out then, and what was typed goes
    /// behind the change.
    internal let isOverlapping: Bool

    internal init(_ edit: TextReplacement, from old: TextSnapshot, to new: TextSnapshot) {
        let (old, new) = (old.string, new.string)
        // Mostly the edited lines are still there, wherever others came or went.
        if let shift = Self.shift(ofLinesAt: edit.range, from: old, to: new) {
            self.edit = Self.shifted(edit, by: shift)
            self.isOverlapping = false
            return
        }
        let change = TextReplacement.difference(from: old, to: new)
        let length = change.text.utf8.count
        self.isOverlapping = edit.range.lowerBound < change.range.upperBound && edit.range.upperBound > change.range.lowerBound
        if self.isOverlapping == true {
            let end = change.range.lowerBound + length
            self.edit = edit.text.isEmpty == true ? nil : TextReplacement(range: end ..< end, text: edit.text)
        }
        else {
            self.edit = Self.shifted(edit, by: edit.range.lowerBound >= change.range.upperBound ? length - change.range.count : 0)
        }
    }

    private static func shifted(_ edit: TextReplacement, by shift: Int) -> TextReplacement {
        return TextReplacement(range: edit.range.lowerBound + shift ..< edit.range.upperBound + shift, text: edit.text)
    }

    /// How far the lines that a range touches have moved, in bytes; nil when one of them changed, or something came between them.
    private static func shift(ofLinesAt range: Range<Int>, from old: String, to new: String) -> Int? {
        let (oldLines, newLines) = (Array(SourceLines(old)), Array(SourceLines(new)))
        guard let first = oldLines.lastIndex(where: { $0.start <= range.lowerBound }), let last = oldLines.lastIndex(where: { $0.start <= max(range.lowerBound, range.upperBound - 1) }),
            // Behind the last line break there is no line yet.
            range.lowerBound < oldLines[first].end || oldLines[first].ending.isEmpty == true
        else {
            return nil
        }
        var removed = Set<Int>()
        var inserted = Set<Int>()
        for change in newLines.map(Self.bytes).difference(from: oldLines.map(Self.bytes)) {
            switch change {
                case .remove(let offset, _, _):
                    removed.insert(offset)
                case .insert(let offset, _, _):
                    inserted.insert(offset)
            }
        }
        // The lines that stayed are the same ones, in the same order, on both sides.
        let kept = zip(oldLines.indices.filter { removed.contains($0) == false }, newLines.indices.filter { inserted.contains($0) == false })
        let places = Dictionary(uniqueKeysWithValues: kept.map { ($0, $1) })
        guard let start = places[first], (first ... last).allSatisfy({ places[$0] == start + $0 - first }) == true else {
            return nil
        }
        return newLines[start].start - oldLines[first].start
    }

    private static func bytes(_ line: SourceLines.Line) -> [UInt8] {
        return Array(line.bytes) + Array(line.ending)
    }
}
