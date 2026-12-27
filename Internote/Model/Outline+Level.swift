import Foundation

/// Changing the level of headings and list items, with everything below them.
extension Outline {
    /// The change that takes a star from a heading and all below it, or adds one; nil for a heading of the first level, which has none to
    /// give.
    internal func changingLevel(ofHeading entry: Entry, inward: Bool, with selection: NSRange) -> Change? {
        guard inward == true || entry.kind.level > 1 else {
            return nil
        }
        let headings = self.entries[entry.index...].prefix { $0.range.location < entry.range.upperBound || $0.index == entry.index }.filter { $0.kind.isItem == false }
        let edits = headings.map { heading in
            let end = heading.range.location + heading.kind.level
            return inward == true ? (range: NSRange(location: end, length: 0), replacement: "*") : (range: NSRange(location: end - 1, length: 1), replacement: "")
        }
        return self.change(by: [SourceEdits(edits)], with: selection)
    }

    /// The change that makes a list item the last one below the item before it, or the next one after its parent; nil without such an item.
    ///
    /// As in Emacs, the items that came after it below its parent are then below it. The bullets and numbers of the lists it leaves and joins
    /// follow.
    internal func changingLevel(ofItem entry: Entry, inward: Bool, with selection: NSRange) -> Change? {
        guard let target = (inward == true ? entry.previous : entry.parent).map({ self.entries[$0] }) else {
            return nil
        }
        let children = self.entries.filter { $0.parent == entry.index }
        let column = inward == true ? self.entries.last { $0.parent == target.index }?.kind.level ?? target.kind.level + self.bulletWidth(of: target) : target.kind.level
        let shift = column - entry.kind.level
        var edits = self.shifting(entry.range, by: shift)
        var joining: Set<Int> = []
        if inward == false {
            if column == 0, self.text.character(at: entry.kind.bullet.location) == 0x2A {
                // A star at the start of a line would be a heading.
                edits.append((range: entry.kind.bullet, replacement: "-"))
            }
            // Items that get below it line up with those that are there already.
            var next = entry.next
            while let last = children.last, let index = next {
                edits += self.shifting(self.entries[index].range, by: last.kind.level + shift - self.entries[index].kind.level)
                joining.insert(index)
                next = self.entries[index].next
            }
        }
        let shifted = SourceEdits(edits)
        let outline = Outline(shifted.applied(to: self.text))
        // Every heading and item is still one, so it has the same place among them.
        let moved = outline.entries[entry.index]
        var numbers = outline.numbering(ofListWith: moved.index, restarting: moved.previous == nil, joining: [moved.index])
        if let other = inward == true ? moved.parent : outline.entries.last(where: { $0.parent == moved.index })?.index {
            numbers += outline.numbering(ofListWith: other, restarting: inward == false && children.isEmpty == true, joining: joining)
        }
        return self.change(by: [shifted, SourceEdits(numbers)], with: selection)
    }

    private func change(by steps: [SourceEdits], with selection: NSRange) -> Change {
        var text = self.text
        var selection = selection
        for step in steps {
            text = step.applied(to: text)
            selection = step.range(of: selection)
        }
        let difference = TextDifference.between(self.text, and: text)
        return Change(range: difference.range, replacement: difference.replacement, selection: selection)
    }

    /// The width of an item's bullet or number with a space, where what is below it starts.
    private func bulletWidth(of entry: Entry) -> Int {
        return self.text.substring(with: entry.kind.bullet).prefix { $0.isWhitespace == false }.count + 1
    }

    // MARK: - Indentation

    /// Moves lines to the side by a number of columns. The lines of a block keep their places to each other.
    private func shifting(_ range: NSRange, by shift: Int) -> [(range: NSRange, replacement: String)] {
        var edits: [(range: NSRange, replacement: String)] = []
        var index = 0
        while index < self.lines.count {
            let end = self.blockEnds[index, default: index]
            if NSLocationInRange(self.lines[index].start, range) == true {
                let lines = self.lines[index ... end].filter { $0.kind != .blank }
                // Text in a block may start further left than the block, but a star there must not become a heading.
                let room = lines.map { $0.column - (self.text.character(at: $0.textStart) == 0x2A && $0.column > 0 ? 1 : 0) }.min() ?? 0
                edits += lines.map { self.indenting($0, by: index == end ? shift : max(shift, -room)) }
            }
            index = end + 1
        }
        return edits
    }

    /// Changes only the end of the white space, so tabs before it stay.
    private func indenting(_ line: OutlineLine, by shift: Int) -> (range: NSRange, replacement: String) {
        let target = line.column + shift
        var column = 0
        var place = line.start
        while place < line.textStart, case let next = OutlineLine.column(after: self.text.character(at: place), at: column), next <= target {
            column = next
            place += 1
        }
        return (range: NSRange(location: place, length: line.textStart - place), replacement: String(repeating: " ", count: target - column))
    }

    // MARK: - Numbers

    /// Counts the numbers of a list anew. It starts with the number it has, or with 1 when its first item is another one than before, and
    /// goes on from every counter. Items that joined the list get a bullet or number like the one before.
    private func numbering(ofListWith index: Int, restarting: Bool, joining joined: Set<Int>) -> [(range: NSRange, replacement: String)] {
        var first = self.entries[index]
        while let previous = first.previous {
            first = self.entries[previous]
        }
        var edits: [(range: NSRange, replacement: String)] = []
        var last: ListBullet?
        for entry in sequence(first: first, next: { $0.next.map { self.entries[$0] } }) {
            let source = self.text.substring(with: entry.kind.bullet)
            guard var bullet = ListBullet(source) else {
                last = nil
                continue
            }
            if let last = last, joined.contains(entry.index) == true {
                bullet = bullet.like(last)
            }
            if let number = bullet.number {
                bullet.number = bullet.counted ?? last?.number.map { $0 + 1 } ?? (entry.previous == nil && restarting == true ? 1 : number)
            }
            if bullet.source != source {
                edits.append((range: entry.kind.bullet, replacement: bullet.source))
            }
            last = bullet
        }
        return edits
    }
}
