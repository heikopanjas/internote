import AppKit

/// Where a table's columns and the text of its cells go in a given width.
///
/// Columns are as wide as their text when there is room. Otherwise the widest ones share what the others leave, and their text wraps. When
/// not even the longest words fit, the text gets smaller, and then words break.
internal final class TableLayout {
    /// How small the text of a table that is too wide may get.
    internal static let leastScale: CGFloat = 0.8
    /// The space between two columns, as a factor of the text size.
    private static let gapFactor: CGFloat = 1.5
    /// The space above and below a row's text, as a factor of the text size.
    private static let paddingFactor: CGFloat = 0.28

    internal let available: CGFloat
    internal let columns: [CGFloat]
    /// How large the text is.
    internal let scale: CGFloat
    internal let gap: CGFloat
    private let padding: CGFloat
    private let table: DrawnTable
    private var heights: [Int: CGFloat] = [:]

    internal init(_ table: DrawnTable, available: CGFloat) {
        self.table = table
        self.available = available
        let cells = table.rows.map { row -> [NSAttributedString] in
            if case .cells(let cells) = row {
                return cells
            }
            return []
        }
        let count = table.alignments.count
        let widest = Self.widths(cells, count: count, least: table.textSize) { Self.width(of: $0) }
        let gap = Self.gapFactor * table.textSize
        let room = max(available - gap * CGFloat(count - 1), 1)
        if widest.reduce(0, +) <= room {
            self.columns = widest
            self.scale = 1
            self.gap = gap
        }
        else {
            let narrowest = Self.widths(cells, count: count, least: table.textSize) { Self.width(ofWordsIn: $0) }
            let needed = narrowest.reduce(0, +) + gap * CGFloat(count - 1)
            let scale = max(min(available / needed, 1), Self.leastScale)
            self.scale = scale
            self.gap = gap * scale
            self.columns = Self.shared(max(available - gap * scale * CGFloat(count - 1), 1), least: narrowest.map { $0 * scale }, most: widest.map { $0 * scale })
        }
        self.padding = (Self.paddingFactor * table.textSize * self.scale).rounded()
    }

    /// The table's whole width.
    internal var width: CGFloat {
        return self.columns.reduce(0, +) + self.gap * CGFloat(self.columns.count - 1)
    }

    /// The height of a line of the source; the text of a row is only laid out when its line is.
    internal func height(ofRow row: Int) -> CGFloat {
        if let height = self.heights[row] {
            return height
        }
        var height: CGFloat = 0
        switch self.table.rows[row] {
            case .hidden:
                break
            case .rule:
                height = 1
            case .cells(let cells):
                let texts = zip(cells, self.columns).map { cell, column in Self.height(of: self.scaled(cell), width: column) }
                height = texts.reduce(self.table.textSize * self.scale, max) + 2 * self.padding
                height += row == self.table.edges.lowerBound ? 1 : 0
                height += row == self.table.edges.upperBound ? 1 : 0
        }
        self.heights[row] = height
        return height
    }

    /// The texts of a row with their places, from the row's upper left corner.
    internal func cells(ofRow row: Int) -> [(text: NSAttributedString, frame: CGRect)] {
        guard case .cells(let cells) = self.table.rows[row] else {
            return []
        }
        // A line keeps its spare height above the letters, so they start a little higher to be in the middle.
        let top = (self.padding * 0.7).rounded() + (row == self.table.edges.lowerBound ? 1 : 0)
        var x: CGFloat = 0
        return zip(cells, self.columns).map { cell, column in
            defer { x += column + self.gap }
            return (self.scaled(cell), CGRect(x: x, y: top, width: column, height: self.height(ofRow: row) - top))
        }
    }

    /// The link in a row at a point from the row's upper left corner.
    internal func link(ofRow row: Int, at point: CGPoint) -> Any? {
        guard let cell = self.cells(ofRow: row).first(where: { $0.frame.contains(point) }) else {
            return nil
        }
        // Laid out only for a pointer over it; the drawing doesn't say where its letters are.
        let storage = NSTextContentStorage()
        let manager = NSTextLayoutManager()
        let container = NSTextContainer(size: CGSize(width: cell.frame.width, height: 0))
        container.lineFragmentPadding = 0
        manager.textContainer = container
        storage.addTextLayoutManager(manager)
        storage.attributedString = cell.text
        manager.ensureLayout(for: manager.documentRange)
        let place = CGPoint(x: point.x - cell.frame.minX, y: point.y - cell.frame.minY)
        guard let fragment = manager.textLayoutFragment(for: place) else {
            return nil
        }
        let inFragment = CGPoint(x: place.x - fragment.layoutFragmentFrame.minX, y: place.y - fragment.layoutFragmentFrame.minY)
        guard let line = fragment.textLineFragments.first(where: { $0.typographicBounds.contains(inFragment) }) else {
            return nil
        }
        let index = line.characterIndex(for: CGPoint(x: inFragment.x - line.typographicBounds.minX, y: 0))
        return index < cell.text.length ? cell.text.attribute(.link, at: index, effectiveRange: nil) : nil
    }

    private func scaled(_ cell: NSAttributedString) -> NSAttributedString {
        guard self.scale < 1 else {
            return cell
        }
        let whole = NSRange(location: 0, length: cell.length)
        let scaled = NSMutableAttributedString(attributedString: cell)
        cell.enumerateAttributes(in: whole) { attributes, range, _ in
            if let font = attributes[.font] as? NSFont, let smaller = NSFont(descriptor: font.fontDescriptor, size: font.pointSize * self.scale),
                let style = attributes[.paragraphStyle] as? NSParagraphStyle
            {
                let lines = NSMutableParagraphStyle()
                lines.setParagraphStyle(style)
                lines.minimumLineHeight *= self.scale
                lines.maximumLineHeight *= self.scale
                scaled.addAttributes([.font: smaller, .paragraphStyle: lines], range: range)
            }
        }
        return scaled
    }

    // MARK: - Widths

    private static func widths(_ rows: [[NSAttributedString]], count: Int, least: CGFloat, _ width: (NSAttributedString) -> CGFloat) -> [CGFloat] {
        var widths = [CGFloat](repeating: least.rounded(.up), count: count)
        for cells in rows {
            for (column, cell) in cells.enumerated() {
                widths[column] = max(widths[column], width(cell))
            }
        }
        return widths
    }

    /// Shares a width between columns: each gets what it needs as long as that is no more than what the others have to do with, and never
    /// less than `least` allows, unless even that is too much.
    internal static func shared(_ width: CGFloat, least: [CGFloat], most: [CGFloat]) -> [CGFloat] {
        let sum = least.reduce(0, +)
        guard sum < width else {
            // The short ones keep what they need.
            return sum == width ? least : Self.shared(width, least: least.map { _ in 0 }, most: least)
        }
        var low: CGFloat = 0
        var high = width
        let widths = { (limit: CGFloat) in zip(least, most).map { min(max(limit, $0), $1) } }
        for _ in 0 ..< 32 {
            let middle = (low + high) / 2
            if widths(middle).reduce(0, +) > width {
                high = middle
            }
            else {
                low = middle
            }
        }
        return widths(low)
    }

    /// The width of a text on one line, with a point to spare, so it isn't wrapped for a rounding error.
    private static func width(of text: NSAttributedString) -> CGFloat {
        return text.length == 0 ? 0 : text.size().width.rounded(.up) + 1
    }

    private static func width(ofWordsIn text: NSAttributedString) -> CGFloat {
        let string = text.string as NSString
        var widest: CGFloat = 0
        var start = 0
        while start < string.length {
            let space = string.rangeOfCharacter(from: .whitespaces, options: [], range: NSRange(location: start, length: string.length - start))
            let end = space.location == NSNotFound ? string.length : space.location
            widest = max(widest, Self.width(of: text.attributedSubstring(from: NSRange(location: start, length: end - start))))
            start = end + 1
        }
        return widest
    }

    private static func height(of text: NSAttributedString, width: CGFloat) -> CGFloat {
        return text.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin).height.rounded(.up)
    }
}
