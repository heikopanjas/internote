import Foundation

/// Decides where a text's pages end, from the places of its lines.
///
/// A heading stays with the two lines after it, and no first or last line of a paragraph stands alone. Where that can't be, such as in a
/// text of nothing but headings, a page ends where it is full.
internal enum PageBreaks {
    internal struct Line: Equatable, Sendable {
        internal let top: CGFloat
        internal let bottom: CGFloat
        /// Which paragraph it belongs to.
        internal let paragraph: Int
        internal var isBlank = false
        /// Whether the text after it belongs to it, as after a heading.
        internal var leadsOn = false

        /// The line in a text that starts further down, after this many other paragraphs.
        internal func moved(by distance: CGFloat, paragraphs: Int) -> Line {
            return Line(top: self.top + distance, bottom: self.bottom + distance, paragraph: self.paragraph + paragraphs, isBlank: self.isBlank, leadsOn: self.leadsOn)
        }
    }

    /// The lines of each page. Blank lines at the top of a page are left out. There is always a page, also without a line,
    /// and a line that is higher than a page has one of its own.
    internal static func pages(_ lines: [Line], height: CGFloat) -> [Range<Int>] {
        var pages: [Range<Int>] = []
        var start = Self.next(in: lines, from: 0)
        while start < lines.count {
            let limit = lines[start].top + height
            var end = start + 1
            while end < lines.count, lines[end].bottom <= limit {
                end += 1
            }
            if Self.next(in: lines, from: end) < lines.count {
                end = (start + 1 ... end).reversed().first { Self.canEnd(before: $0, start: start, lines) } ?? end
            }
            pages.append(start ..< end)
            start = Self.next(in: lines, from: end)
        }
        return pages.isEmpty == true ? [0 ..< 0] : pages
    }

    /// The first line from here on that isn't blank.
    private static func next(in lines: [Line], from index: Int) -> Int {
        return lines[index...].firstIndex { $0.isBlank == false } ?? lines.count
    }

    private static func canEnd(before end: Int, start: Int, _ lines: [Line]) -> Bool {
        let last = lines[start ..< end].indices.reversed().filter { lines[$0].isBlank == false }.prefix(2)
        // A heading at the end, or with one line after it.
        guard last.contains(where: { lines[$0].leadsOn }) == false, let latest = last.first else {
            return false
        }
        let next = Self.next(in: lines, from: end)
        let paragraph = lines[latest].paragraph
        guard next < lines.count, lines[next].paragraph == paragraph else {
            return true
        }
        let isFirst = latest == 0 || lines[latest - 1].paragraph != paragraph
        let isLast = next == lines.count - 1 || lines[next + 1].paragraph != paragraph
        return isFirst == false && isLast == false
    }
}
