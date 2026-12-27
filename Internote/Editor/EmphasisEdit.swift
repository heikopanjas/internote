import AppKit

/// Turns formats of org source on and off for a selection, or for the word at the caret.
///
/// Every line is formatted on its own, without stars, bullets, checkboxes, and tags. Org takes markers only at the borders of words, so part
/// of a word becomes the whole word, and white space at the ends stays outside.
@MainActor
internal struct EmphasisEdit {
    internal struct Change: Equatable {
        internal let range: NSRange
        internal let replacement: String
        internal let selection: NSRange
    }

    internal let text: NSString

    /// Whether everything selected, or the word at the caret, has the format. It stops at the first paragraph that doesn't.
    internal func isOn(_ format: TextFormat, in selection: NSRange) -> Bool {
        var hasTarget = false
        for paragraph in self.paragraphs(in: selection) {
            let target = paragraph.target(of: selection)
            guard target.isEmpty == true || paragraph.has(format, at: target) == true else {
                return false
            }
            hasTarget = hasTarget == true || target.isEmpty == false
        }
        return hasTarget
    }

    /// Whether there is anything to format: selected text, or a word at the caret.
    internal func hasTarget(in selection: NSRange) -> Bool {
        return self.paragraphs(in: selection).contains { $0.target(of: selection).isEmpty == false }
    }

    /// The change that turns the format off when everything has it, and else on; nil when org can't express it.
    internal func toggle(_ format: TextFormat, in selection: NSRange) -> Change? {
        let paragraphs = Array(self.paragraphs(in: selection))
        guard let first = paragraphs.first, let last = paragraphs.last else {
            return nil
        }
        let isOn = self.isOn(format, in: selection)
        var result = ""
        var location = first.start
        var start: Int?
        var end = 0
        for paragraph in paragraphs {
            result += self.text.substring(with: NSRange(location: location, length: paragraph.start - location))
            let offset = first.start + (result as NSString).length
            guard let changed = paragraph.setting(format, isOn: isOn == false, at: paragraph.target(of: selection)) else {
                return nil
            }
            // The selection keeps the same characters.
            let shown = paragraph.shown(in: selection)
            if let firstShown = shown.first, let lastShown = shown.last {
                start = start ?? offset + changed.place(of: firstShown)
                end = offset + changed.place(of: lastShown) + (selection.length > 0 || selection.location > paragraph.start + lastShown ? 1 : 0)
            }
            result += changed.string
            location = paragraph.end
        }
        let range = NSRange(location: first.start, length: last.end - first.start)
        guard result != self.text.substring(with: range), let start = start else {
            return nil
        }
        return Change(range: range, replacement: result, selection: selection.length > 0 ? NSRange(location: start, length: end - start) : NSRange(location: end, length: 0))
    }

    /// The headings, list items, and paragraphs that the selection touches, each read only when it is needed.
    private func paragraphs(in selection: NSRange) -> some Sequence<FormattedParagraph> {
        return self.ranges(in: selection).lazy.map { FormattedParagraph(string: self.text.substring(with: $0) as NSString, start: $0.location) }
    }

    private func ranges(in selection: NSRange) -> [NSRange] {
        var ranges: [NSRange] = []
        var location = self.text.paragraphRange(for: NSRange(location: selection.location, length: 0)).location
        var isInBlock = OrgBlocks.isInside(location, of: self.text)
        repeat {
            var range = self.text.paragraphRange(for: NSRange(location: location, length: 0))
            if self.isText(range) == true {
                while self.startsText(range) == false, range.location > 0, case let above = self.text.paragraphRange(for: NSRange(location: range.location - 1, length: 0)),
                    self.isText(above) == true
                {
                    range = NSUnionRange(range, above)
                }
                while range.upperBound < self.text.length, case let below = self.text.paragraphRange(for: NSRange(location: range.upperBound, length: 0)),
                    self.isText(below) == true, self.startsText(below) == false
                {
                    range = NSUnionRange(range, below)
                }
                if isInBlock == false {
                    ranges.append(range)
                }
            }
            else {
                isInBlock = OrgBlocks.isBorder(self.text.substring(with: range)) ?? isInBlock
            }
            location = range.upperBound
        } while location < selection.upperBound
        return ranges
    }

    /// Whether lines start with a heading or a list item, which no format reaches into from above.
    private func startsText(_ lines: NSRange) -> Bool {
        let line = self.text.substring(with: self.text.paragraphRange(for: NSRange(location: lines.location, length: 0)))
        return line.prefixMatch(of: #/\*+ |[ \t]*(?:[-+*]|\d+[.)])\s/#) != nil
    }

    /// Whether a line holds text org formats: no blank line, keyword, comment, table, or fixed-width line, and no drawer.
    private func isText(_ line: NSRange) -> Bool {
        let string = self.text.substring(with: line)
        return string.allSatisfy(\.isWhitespace) == false && string.prefixMatch(of: /[ \t]*(?:#\+|#(?:\s|$)|:(?:\s|[\w@-]+:)|\|)/) == nil
    }
}
