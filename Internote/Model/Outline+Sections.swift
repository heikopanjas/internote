import Foundation

/// What belongs to a heading.
extension Outline {
    /// The heading whose own line has a location.
    internal func heading(at location: Int) -> Entry? {
        return self.entry(at: NSRange(location: location, length: 0)).flatMap { $0.kind.isItem == true ? nil : $0 }
    }

    /// Every heading below another one.
    internal func subheadings(of heading: Entry) -> [Entry] {
        return self.entries[(heading.index + 1)...].prefix { $0.range.location < heading.range.upperBound }.filter { $0.kind.isItem == false }
    }

    /// The headings right below another one, without those below them.
    internal func children(of heading: Entry) -> [Entry] {
        var end = heading.lineEnd
        return self.subheadings(of: heading).filter { entry in
            guard entry.range.location >= end else {
                return false
            }
            end = entry.range.upperBound
            return true
        }
    }

    /// The lines below a heading up to the next one that isn't below it, blank ones at the end included; nil without any text there.
    internal func body(of heading: Entry) -> NSRange? {
        guard heading.range.upperBound > heading.lineEnd else {
            return nil
        }
        let start = self.text.paragraphRange(for: NSRange(location: heading.lineEnd, length: 0)).upperBound
        let next = self.entries[(heading.index + 1)...].first { $0.kind.isItem == false && $0.kind.level <= heading.kind.level }
        return NSRange(location: start, length: (next?.range.location ?? self.text.length) - start)
    }

    /// The same for folding: nil when there is only a drawer, which doesn't show anyway.
    internal func foldableBody(of heading: Entry) -> NSRange? {
        let drawer = HeadingDrawers.drawer(startingAt: self.text.paragraphRange(for: NSRange(location: heading.lineEnd, length: 0)).upperBound, in: self.text)
        return drawer.map { heading.range.upperBound <= $0.hidden.upperBound } == true ? nil : self.body(of: heading)
    }

    internal func title(of heading: Entry) -> String {
        let start = heading.range.location + heading.kind.level
        return self.text.substring(with: NSRange(location: start, length: heading.lineEnd - start))
    }

    /// A number that stays the same as long as everything below a heading does, wherever the heading goes and on whatever level.
    internal func fingerprint(of heading: Entry) -> Int {
        var hasher = Hasher()
        var start = heading.lineEnd
        for entry in self.subheadings(of: heading) {
            hasher.combine(self.text.substring(with: NSRange(location: start, length: entry.range.location - start)))
            hasher.combine(entry.kind.level - heading.kind.level)
            start = entry.range.location + entry.kind.level
        }
        hasher.combine(self.text.substring(with: NSRange(location: start, length: heading.range.upperBound - start)))
        return hasher.finalize()
    }
}
