import AppKit

/// Editing around the property drawers below headings, which a note doesn't show (`HeadingDrawers`): a drawer stays right below its heading whatever
/// is typed or deleted beside it, and goes only with it.
extension MarkupTextView {
    /// A range that doesn't end inside a drawer: what is deleted next to one goes on behind it.
    private func outsideDrawers(_ range: NSRange) -> NSRange {
        let length = self.hiddenText.text.length
        let isHidden = { (location: Int) in self.drawers.drawer(hiding: location, in: length) }
        let start = isHidden(range.location)?.line.upperBound ?? range.location
        let end = range.length > 0 ? isHidden(range.upperBound)?.hidden.upperBound ?? range.upperBound : start
        return NSRange(location: start, length: max(end - start, 0))
    }

    /// The change that keeps a drawer below its heading, or takes it along with the heading; nil for a change that doesn't touch any.
    internal func editBesideDrawer(_ asked: NSRange, with replacement: String) -> HiddenText.Edit? {
        guard self.drawers.isEmpty == false else {
            return nil
        }
        let range = self.outsideDrawers(asked)
        let text = self.hiddenText
        guard let drawer = self.drawers.drawer(below: range.location) else {
            return range == asked ? nil : text.edit(range, with: replacement)
        }
        let edit =
            range.length > 0
            ? text.edit(range, with: replacement)
            : HiddenText.Edit(range: range, replacement: replacement, caret: range.location + (replacement as NSString).length)
        if edit.range.location <= drawer.heading.location {
            // The heading goes, stars and all, and its drawer with it. In front of the stars nothing happens to it.
            let isHeadingGone = edit.range.upperBound >= drawer.heading.upperBound && edit.range.upperBound < drawer.hidden.upperBound
            return isHeadingGone == true ? self.edit(edit, removing: drawer) : range == asked ? nil : edit
        }
        let isAcross = range.upperBound >= drawer.hidden.upperBound
        guard isAcross == true || replacement.contains(where: \.isNewline) == true && range.upperBound <= drawer.line.upperBound else {
            return range == asked ? nil : edit
        }
        return self.edit(edit, keeping: drawer, isAcross: isAcross)
    }

    private func edit(_ edit: HiddenText.Edit, removing drawer: HeadingDrawers.Drawer) -> HiddenText.Edit {
        let rest = self.lineBreak(endingAt: drawer.hidden.upperBound)
        let range = NSRange(location: edit.range.location, length: drawer.hidden.upperBound - edit.range.location)
        return HiddenText.Edit(range: range, replacement: edit.replacement + rest, caret: edit.caret)
    }

    /// Puts the drawer below the first line of what the change leaves of the heading's line.
    private func edit(_ edit: HiddenText.Edit, keeping drawer: HeadingDrawers.Drawer, isAcross: Bool) -> HiddenText.Edit {
        let string = self.hiddenText.text.mutableString
        let line = edit.range.location <= drawer.heading.upperBound ? drawer.heading : drawer.line
        var lineEnd = 0
        var end = 0
        string.getParagraphStart(nil, end: &end, contentsEnd: &lineEnd, for: NSRange(location: edit.range.upperBound, length: 0))
        lineEnd = isAcross == true ? lineEnd : line.upperBound
        end = isAcross == true ? end : drawer.hidden.upperBound
        // Below a heading its planning line stays too, unless it was deleted.
        let below = isAcross == true ? drawer.hidden.location : string.paragraphRange(for: line).upperBound
        let lineBreak = string.substring(with: NSRange(location: line.upperBound, length: string.paragraphRange(for: line).upperBound - line.upperBound))
        let kept = string.substring(with: NSRange(location: below, length: drawer.hidden.upperBound - self.lineBreak(endingAt: drawer.hidden.upperBound).utf16.count - below))
        let combined = (edit.replacement + string.substring(with: NSRange(location: edit.range.upperBound, length: max(lineEnd - edit.range.upperBound, 0)))) as NSString
        var firstEnd = 0
        var nextStart = 0
        combined.getParagraphStart(nil, end: &nextStart, contentsEnd: &firstEnd, for: NSRange(location: 0, length: 0))
        let first = combined.substring(to: firstEnd)
        let hasRest = nextStart > firstEnd
        let rest = hasRest == true ? lineBreak + combined.substring(from: nextStart) : ""
        let caret = edit.caret - edit.range.location
        let shift = caret > firstEnd ? firstEnd - nextStart + ((lineBreak + kept + lineBreak) as NSString).length : 0
        return HiddenText.Edit(
            range: NSRange(location: edit.range.location, length: end - edit.range.location),
            replacement: first + lineBreak + kept + rest + self.lineBreak(endingAt: end), caret: edit.range.location + caret + shift)
    }

    /// The line break right before a location, or nothing.
    private func lineBreak(endingAt location: Int) -> String {
        let string = self.hiddenText.text.mutableString
        var end = 0
        string.getParagraphStart(nil, end: nil, contentsEnd: &end, for: NSRange(location: max(location - 1, 0), length: 0))
        return string.substring(with: NSRange(location: min(end, location), length: max(location - end, 0)))
    }
}
