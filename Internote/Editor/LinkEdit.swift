import Foundation

/// Writes a link into org source, `[[target][text]]`, at the caret, around the selection, or in place of the link that is there.
internal struct LinkEdit {
    /// What a link replaces, and the text it keeps; nil for one of its own.
    internal struct Place: Equatable {
        internal let range: NSRange
        internal let label: String?
    }

    internal let text: NSString

    /// Where a link can go; nil in a table, a keyword, a comment, or a block such as source code, and for a selection of several lines or with half a
    /// link in it. In a link it is the whole link, which gets another target and keeps its text.
    internal func place(for selection: NSRange) -> Place? {
        var start = 0
        var end = 0
        self.text.getParagraphStart(&start, end: nil, contentsEnd: &end, for: NSRange(location: selection.location, length: 0))
        let line = self.text.substring(with: NSRange(location: start, length: end - start))
        guard selection.upperBound <= end, OutlineLine.isMarkup(line) == false, self.isInVerbatimBlock(start) == false else {
            return nil
        }
        for match in OrgLinks.matches(in: line) {
            let range = NSRange(match.range, in: line)
            let link = NSRange(location: start + range.location, length: range.length)
            // At its edges the caret is beside it.
            let isInside = selection.location > link.location && selection.upperBound < link.upperBound
            if isInside == true || selection == link {
                return Place(range: link, label: match.label.map(String.init))
            }
            if NSIntersectionRange(selection, link).length > 0 {
                return nil
            }
        }
        let selected = self.text.substring(with: selection)
        return Place(range: selection, label: selected.allSatisfy(\.isWhitespace) == true ? nil : selected)
    }

    /// Whether a line is in a block whose text org doesn't read, unlike that of a quote.
    private func isInVerbatimBlock(_ start: Int) -> Bool {
        let outline = Outline(self.text)
        return outline.blockEnds.contains { outline.lines[$0.key].start <= start && start <= outline.lines[$0.value].start }
    }

    /// The link to `target`, as org writes targets, at a place, with `title` as its text when the place has none; the target itself shows without
    /// either. Nil when org would read something else.
    internal static func link(to target: String, title: String?, at place: Place) -> String? {
        let label = OrgLinks.label((place.label ?? title ?? "").trimmingCharacters(in: .whitespaces))
        let link = label.isEmpty == true ? "[[\(target)]]" : "[[\(target)][\(label)]]"
        let read = OrgLinks.matches(in: link)
        return target.contains(where: \.isNewline) == false && read.count == 1 && read[0].range == link.startIndex ..< link.endIndex && read[0].target == target ? link : nil
    }
}
