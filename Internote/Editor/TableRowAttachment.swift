import AppKit

/// Draws one line of a table's source as the table's layout has it.
internal final class TableRowAttachment: NSTextAttachment {
    internal init(table: DrawnTable, row: Int, layout: TableLayout) {
        super.init(data: nil, ofType: nil)
        let size = NSSize(width: layout.width, height: layout.height(ofRow: row))
        let image = NSImage(size: NSSize(width: size.width, height: max(size.height, 1)), flipped: true) { bounds in
            Self.draw(row, of: table, layout, in: bounds)
            return true
        }
        // Drawn anew each time, so its colors follow the appearance.
        image.cacheMode = .never
        self.image = image
        self.bounds = NSRect(origin: .zero, size: size)
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    private static func draw(_ row: Int, of table: DrawnTable, _ layout: TableLayout, in bounds: CGRect) -> Void {
        let line = CGRect(x: 0, y: 0, width: bounds.width, height: 1)
        switch table.rows[row] {
            case .hidden:
                break
            case .rule:
                NSColor.tertiaryLabelColor.setFill()
                line.fill(using: .sourceOver)
            case .cells:
                NSColor.secondaryLabelColor.setFill()
                if row == table.edges.lowerBound {
                    line.fill(using: .sourceOver)
                }
                if row == table.edges.upperBound {
                    line.offsetBy(dx: 0, dy: bounds.height - 1).fill(using: .sourceOver)
                }
                for (text, frame) in layout.cells(ofRow: row) {
                    text.draw(with: frame, options: .usesLineFragmentOrigin)
                }
        }
    }
}
