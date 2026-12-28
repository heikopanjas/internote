import AppKit

/// An org table as the text shows it: the value of `NoteStyler.tableAttribute` on its lines, whose text stays the source. Each line is drawn
/// on its own (`TableRowAttachment`), so a long table is laid out only where it shows.
internal final class DrawnTable: NSObject {
    /// One line of the source.
    internal enum Row {
        /// A line between two rows.
        case rule
        case cells([NSAttributedString])
        /// Nothing to see, such as a row of alignment cookies, or a rule at the table's edge, which has a line anyway.
        case hidden
    }

    internal let rows: [Row]
    internal let alignments: [NSTextAlignment]
    /// The size of the table's text, which its spaces follow.
    internal let textSize: CGFloat
    /// Where the table starts, such as below the text of a list item.
    internal let indent: CGFloat
    /// The first and the last row with cells, which draw the lines above and below the table.
    internal let edges: ClosedRange<Int>
    private var latest: TableLayout?

    /// Nil without a cell to draw.
    internal init?(rows: [Row], alignments: [NSTextAlignment], textSize: CGFloat, indent: CGFloat) {
        let drawn = rows.indices.filter { index in
            if case .cells = rows[index] {
                return true
            }
            return false
        }
        guard alignments.isEmpty == false, let first = drawn.first, let last = drawn.last else {
            return nil
        }
        self.edges = first ... last
        self.rows = rows.enumerated().map { index, row in
            if case .rule = row, (first ... last).contains(index) == false {
                return .hidden
            }
            return row
        }
        self.alignments = alignments
        self.textSize = textSize
        self.indent = indent
    }

    /// The layout for a width, which is kept until another one is asked for.
    internal func layout(width: CGFloat) -> TableLayout {
        if let latest = self.latest, latest.available == width {
            return latest
        }
        let layout = TableLayout(self, available: width)
        self.latest = layout
        return layout
    }

    // MARK: - Showing

    /// A line of a styled text as it is drawn in a width; nil when it is no line of a table. It is as long as the range.
    @MainActor
    internal static func shown(in text: NSAttributedString, range: NSRange, width: CGFloat) -> NSAttributedString? {
        guard range.length > 0, let table = text.attribute(NoteStyler.tableAttribute, at: range.location, effectiveRange: nil) as? DrawnTable,
            let row = text.attribute(NoteStyler.tableRowAttribute, at: range.location, effectiveRange: nil) as? Int
        else {
            return nil
        }
        let source = text.attributedSubstring(from: range).string
        let ending = source.utf16.reversed().prefix { $0 == 0x0A || $0 == 0x0D }.count
        // Characters without a width stand in for the rest, so the line has nothing to wrap.
        let rest = String(repeating: "\u{200B}", count: range.length - ending - 1) + String(decoding: source.utf16.suffix(ending), as: UTF16.self)
        let layout = table.layout(width: max(width - table.indent, table.textSize))
        let shown = NSMutableAttributedString(attachment: TableRowAttachment(table: table, row: row, layout: layout))
        shown.append(NSAttributedString(string: rest))
        let style = NSMutableParagraphStyle()
        style.firstLineHeadIndent = table.indent
        style.headIndent = table.indent
        // TextKit doesn't make a line as high as an attachment in it.
        style.minimumLineHeight = layout.height(ofRow: row)
        style.maximumLineHeight = style.minimumLineHeight
        style.paragraphSpacingBefore = row == table.edges.lowerBound ? (table.textSize * 0.4).rounded() : 0
        style.paragraphSpacing = row == table.edges.upperBound ? (table.textSize * 0.6).rounded() : 0
        shown.addAttributes([.font: NoteStyler.hiddenFont, .paragraphStyle: style], range: NSRange(location: 0, length: shown.length))
        return shown
    }
}
