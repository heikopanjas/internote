import Foundation

/// Turns lines of org source into list items or checkboxes, and back into text.
///
/// Lines that org reads as something else stay as they are: headings, tables, keywords, comments, and the text of blocks such as source code.
internal struct ListItemEdit {
    internal enum Kind: CaseIterable {
        case item
        case checkbox

        internal var displayName: String {
            switch self {
                case .item:
                    return String(localized: "List Item")
                case .checkbox:
                    return String(localized: "Checkbox")
            }
        }
    }

    internal struct Change: Equatable {
        internal let range: NSRange
        internal let replacement: String
        internal let selection: NSRange
    }

    /// A line that can change: what it is, and the bullet and checkbox with the space after them, which are empty in ordinary text.
    private struct Line {
        let kind: Kind?
        let markup: NSRange
        /// The bullet or number itself.
        let bullet: String
        /// What follows the markup.
        let text: String
        let isIndented: Bool
    }

    internal let text: NSString

    /// Whether everything selected is of this kind already.
    internal func isOn(_ kind: Kind, in selection: NSRange) -> Bool {
        let lines = self.lines(in: selection)
        return lines.isEmpty == false && lines.allSatisfy { $0.kind == kind }
    }

    /// The change that makes every line this kind, or ordinary text when all of them are it already; nil when there is nothing to change, or when org
    /// would read what is left as something else, such as a heading.
    internal func toggle(_ kind: Kind, in selection: NSRange) -> Change? {
        let lines = self.lines(in: selection)
        let isOn = self.isOn(kind, in: selection)
        guard let first = lines.first, let last = lines.last, isOn == false || lines.allSatisfy(Self.staysText) == true else {
            return nil
        }
        var result = ""
        var location = first.markup.location
        var start = selection.location
        var end = selection.upperBound
        for line in lines {
            result += self.text.substring(with: NSRange(location: location, length: line.markup.location - location))
            let markup = isOn == true ? "" : Self.markup(kind, bullet: line.bullet)
            result += markup
            location = line.markup.upperBound
            let place = first.markup.location + (result as NSString).length
            start = Self.place(of: selection.location, after: line.markup, at: place) ?? start
            end = Self.place(of: selection.upperBound, after: line.markup, at: place) ?? end
        }
        let range = NSRange(location: first.markup.location, length: last.markup.upperBound - first.markup.location)
        return Change(range: range, replacement: result, selection: NSRange(location: start, length: end - start))
    }

    private static func markup(_ kind: Kind, bullet: String) -> String {
        return (bullet.isEmpty == true ? "-" : bullet) + (kind == .checkbox ? " [ ] " : " ")
    }

    /// Where a location is after the markup that ends at `place` now; nil for one before the markup, which stays.
    private static func place(of location: Int, after markup: NSRange, at place: Int) -> Int? {
        guard location >= markup.location else {
            return nil
        }
        return place + max(location - markup.upperBound, 0)
    }

    /// Whether the line is ordinary text without its markup.
    private static func staysText(_ line: Line) -> Bool {
        let isHeading = line.isIndented == false && line.text.prefixMatch(of: /\*+(?: |$)/) != nil
        return isHeading == false && OutlineLine.isMarkup(line.text) == false
    }

    // MARK: - Lines

    /// The selected lines that can change. A blank one can only on its own.
    private func lines(in selection: NSRange) -> [Line] {
        let outline = Outline(self.text)
        var selected: [OutlineLine] = []
        var changeable: [Line] = []
        /// The line that ends the block the lines are in.
        var blockEnd = -1
        for (index, line) in outline.lines.enumerated() {
            blockEnd = outline.blockEnds[index] ?? blockEnd
            // A selection that ends at the start of a line doesn't have that line.
            if line.end >= selection.location, line.start < selection.upperBound || line.start == selection.location {
                selected.append(line)
                changeable += index <= blockEnd ? [] : [self.changeable(line)].compactMap(\.self)
                if index > blockEnd, line.kind == .blank, line.end >= selection.upperBound, selected.count == 1 {
                    return [Self.blank(at: line.textStart)]
                }
            }
        }
        // The empty line after the last line break is no line of the text.
        return selected.isEmpty == true ? [Self.blank(at: selection.location)] : changeable
    }

    private static func blank(at location: Int) -> Line {
        return Line(kind: nil, markup: NSRange(location: location, length: 0), bullet: "", text: "", isIndented: false)
    }

    private func changeable(_ line: OutlineLine) -> Line? {
        let content = self.text.substring(with: NSRange(location: line.textStart, length: line.end - line.textStart))
        switch line.kind {
            case .item(_, let bullet, _):
                let rest = self.text.substring(with: NSRange(location: bullet.upperBound, length: line.end - bullet.upperBound))
                let checkbox = rest.prefixMatch(of: /[ \t]+\[[ xX\-]\](?:[ \t]+|$)/)
                let length = checkbox.map { $0.output.utf16.count } ?? rest.prefix { $0 == " " || $0 == "\t" }.utf16.count
                let markup = NSRange(location: line.textStart, length: bullet.upperBound + length - line.textStart)
                let text = self.text.substring(with: NSRange(location: markup.upperBound, length: line.end - markup.upperBound))
                return Line(kind: checkbox == nil ? .item : .checkbox, markup: markup, bullet: self.text.substring(with: bullet), text: text, isIndented: line.column > 0)
            case .text where OutlineLine.isMarkup(content) == false:
                return Line(kind: nil, markup: NSRange(location: line.textStart, length: 0), bullet: "", text: content, isIndented: line.column > 0)
            default:
                return nil
        }
    }
}
