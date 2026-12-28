import AppKit

/// Tables show drawn, so the caret can't be in one: it is selected, moved past, copied, and deleted as a whole. Only the lines the user is
/// typing stay text until the caret leaves them.
extension MarkupTextView {
    private var text: NSMutableAttributedString {
        return self.textStorage ?? NSTextStorage()
    }

    /// The lines of the table at a location, drawn or not. The end of a text whose last line is a table belongs to it.
    private func tableLines(at location: Int) -> NSRange? {
        let text = self.text
        let isEnd = location > 0 && location == text.length && text.mutableString.character(at: location - 1) != 0x0A
        let place = isEnd == true ? location - 1 : location
        var lines = NSRange()
        // Where there is none, its range would be all the text up to the next one, which takes long to find.
        guard place < text.length, text.attribute(NoteStyler.tableAttribute, at: place, effectiveRange: nil) != nil else {
            return nil
        }
        text.attribute(NoteStyler.tableAttribute, at: place, longestEffectiveRange: &lines, in: NSRange(location: 0, length: text.length))
        return lines
    }

    /// The lines of the drawn table at a location.
    internal func drawnTable(at location: Int) -> NSRange? {
        return self.tableLines(at: location).flatMap { self.isTyped($0) == true ? nil : $0 }
    }

    /// Whether the user is typing in these lines.
    internal func isTyped(_ lines: NSRange) -> Bool {
        return self.typedLines.map { NSIntersectionRange($0, lines).length > 0 } == true
    }

    /// The drawn table that is selected, and nothing else.
    internal var selectedTable: NSRange? {
        let selection = self.selectedRange()
        return selection.length > 0 && self.drawnTable(at: selection.location) == selection ? selection : nil
    }

    // MARK: - Selecting

    /// A selection with no end inside a drawn table: a caret there selects the table, and a selection takes it along or leaves it out,
    /// depending on the direction it changes in. One that started in the table keeps it.
    internal func outsideTables(_ ranges: [NSValue]) -> [NSValue] {
        guard ranges.count == 1, let range = ranges.first?.rangeValue, self.hasMarkedText() == false else {
            return ranges
        }
        if range.length == 0 {
            return self.drawnTable(at: range.location).map { [NSValue(range: $0)] } ?? ranges
        }
        let old = self.selectedRange()
        let first = self.drawnTable(at: range.location)
        let last = self.drawnTable(at: range.upperBound)
        var start = range.location
        var end = range.upperBound
        if let table = first, start > table.location {
            start = start > old.location && old.upperBound > table.upperBound ? table.upperBound : table.location
        }
        if let table = last, end > table.location {
            end = end < old.upperBound && old.location < table.location ? table.location : table.upperBound
        }
        // A drag inside one table, or a double-click.
        if start >= end, let table = first {
            return [NSValue(range: table)]
        }
        return [NSValue(range: NSRange(location: start, length: end - start))]
    }

    // MARK: - Typing

    /// Keeps the table the caret is typing in as text, and draws the one it left. One that a deletion brought to the caret, or that was
    /// pasted, isn't being typed.
    internal func followTyping() -> Void {
        let selection = self.selectedRange()
        let lines = selection.length == 0 ? self.tableLines(at: selection.location) : nil
        let isTyping = self.typedLines != nil || self.isPasting == false && lines.map { $0.location < selection.location } == true
        self.show(typedLines: isTyping == true ? lines : nil)
    }

    /// Draws the table that was typed once the caret is elsewhere.
    internal func leaveTypedLines() -> Void {
        if let typed = self.typedLines, self.tableLines(at: self.selectedRange().location).map({ NSIntersectionRange($0, typed).length > 0 }) != true {
            self.show(typedLines: nil)
        }
    }

    private func show(typedLines lines: NSRange?) -> Void {
        let old = self.typedLines
        self.typedLines = lines
        // While it is typed its lines are laid out with every change anyway.
        if old == nil || lines == nil {
            self.redraw([old, lines].compactMap(\.self))
        }
    }

    /// Lays lines out again whose look changed without their attributes.
    internal func redraw(_ lines: [NSRange]) -> Void {
        guard lines.isEmpty == false, let storage = self.textStorage else {
            return
        }
        let whole = NSRange(location: 0, length: storage.length)
        storage.beginEditing()
        for range in lines.compactMap({ $0.intersection(whole) }) {
            storage.edited(.editedAttributes, range: range, changeInLength: 0)
        }
        storage.endEditing()
    }

    /// Tables are laid out for one width.
    internal func redrawTables() -> Void {
        var tables: [NSRange] = []
        self.text.enumerateAttribute(NoteStyler.tableAttribute, in: NSRange(location: 0, length: self.text.length)) { value, range, _ in
            tables += value == nil ? [] : [range]
        }
        self.redraw(tables)
    }

    // MARK: - Commands

    /// What a command does to the table that is selected: the arrow keys go past it, and Return starts a line below it instead of replacing
    /// it. Returns false for any other command, and at the start of the text, where the way up leads out of it.
    internal func handle(_ selector: Selector, with table: NSRange) -> Bool {
        switch selector {
            case #selector(self.moveLeft(_:)), #selector(self.moveBackward(_:)), #selector(self.moveUp(_:)):
                guard table.location > 0 else {
                    return false
                }
                self.moveCaret(to: table.location - 1)
            case #selector(self.moveRight(_:)), #selector(self.moveForward(_:)), #selector(self.moveDown(_:)):
                self.moveCaret(to: table.upperBound)
            case #selector(self.insertNewline(_:)), #selector(self.insertLineBreak(_:)), #selector(self.insertNewlineIgnoringFieldEditor(_:)):
                self.insert("", below: table)
            case #selector(self.insertTab(_:)):
                NSSound.beep()
            default:
                return false
        }
        return true
    }

    private func moveCaret(to location: Int) -> Void {
        self.setSelectedRange(NSRange(location: location, length: 0))
        self.scrollRangeToVisible(self.selectedRange())
    }

    /// Puts a text on a line of its own below a table.
    internal func insert(_ typed: String, below table: NSRange) -> Void {
        let endsLine = self.text.mutableString.character(at: table.upperBound - 1) == 0x0A
        let caret = table.upperBound + (typed as NSString).length + (endsLine == true ? 0 : 1)
        self.apply(HiddenText.Edit(range: NSRange(location: table.upperBound, length: 0), replacement: endsLine == true ? "\(typed)\n" : "\n\(typed)", caret: caret))
    }

    /// Selects the table a deletion would break: one that is only partly in the range, or whose first line would be joined to a text.
    /// Returns whether there was one.
    internal func selectTable(brokenByDeleting range: NSRange) -> Bool {
        guard range.length > 0 else {
            return false
        }
        let first = self.drawnTable(at: range.location)
        let last = self.drawnTable(at: range.upperBound - 1)
        if let table = [first, last].compactMap(\.self).first(where: { NSIntersectionRange($0, range) != $0 }) {
            self.setSelectedRange(table)
            return true
        }
        let string = self.text.mutableString
        guard let next = self.drawnTable(at: range.upperBound), next.location == range.upperBound, string.paragraphRange(for: range).location < range.location else {
            return false
        }
        self.setSelectedRange(next)
        return true
    }

    // MARK: - Links

    /// The link in a cell at a point of the view, with a location in its line.
    internal func tableLink(at point: NSPoint) -> (link: Any, location: Int)? {
        let origin = self.textContainerOrigin
        let place = NSPoint(x: point.x - origin.x, y: point.y - origin.y)
        guard let manager = self.textLayoutManager, let fragment = manager.textLayoutFragment(for: place), let line = fragment.textLineFragments.first else {
            return nil
        }
        let location = manager.offset(from: manager.documentRange.location, to: fragment.rangeInElement.location)
        guard self.drawnTable(at: location) != nil, let table = self.text.attribute(NoteStyler.tableAttribute, at: location, effectiveRange: nil) as? DrawnTable,
            let row = self.text.attribute(NoteStyler.tableRowAttribute, at: location, effectiveRange: nil) as? Int
        else {
            return nil
        }
        let corner = CGPoint(
            x: fragment.layoutFragmentFrame.minX + line.typographicBounds.minX, y: fragment.layoutFragmentFrame.minY + line.typographicBounds.maxY)
        let layout = table.layout(width: max(self.tableWidth - table.indent, table.textSize))
        let inRow = CGPoint(x: place.x - corner.x, y: place.y - corner.y + layout.height(ofRow: row))
        return layout.link(ofRow: row, at: inRow).map { ($0, location) }
    }

    /// The width tables are laid out in.
    internal var tableWidth: CGFloat {
        return self.textContainer.map { $0.size.width - 2 * $0.lineFragmentPadding } ?? 0
    }
}
