import Foundation

/// The headings and list items of org source, each with everything below it, and the changes that move them.
///
/// As in Emacs, a heading ends at the next one of its level or above, and a list item at the next text that isn't indented more than its
/// bullet, or after two blank lines. What looks like either in a block such as source code is only text.
internal struct Outline {
    internal struct Entry: Equatable {
        /// From the start of its line to the end of the last line below it that isn't blank, without the line break.
        internal fileprivate(set) var range: NSRange
        /// The end of its own line.
        internal let lineEnd: Int
        internal let kind: OutlineLine.Kind
        /// Its place in `entries`.
        internal let index: Int
        /// The item a list item is below.
        internal let parent: Int?
        /// The entries before and after it on the same level under the same parent.
        internal fileprivate(set) var previous: Int?
        internal fileprivate(set) var next: Int?
    }

    internal enum Direction {
        case up
        case down
        /// Out of what it is below, and into what is before it.
        case left
        case right
    }

    internal struct Change: Equatable {
        internal let range: NSRange
        internal let replacement: String
        internal let selection: NSRange
    }

    internal private(set) var entries: [Entry] = []
    internal let text: NSString
    internal let lines: [OutlineLine]
    /// For every line that starts a block org doesn't read, the line that ends it. A block that never ends is ordinary text.
    internal let blockEnds: [Int: Int]
    /// The entries that aren't finished yet, from the outside in, while the text is read.
    private var open: [Int] = []

    /// Blocks whose text org doesn't read.
    private static let verbatimBlocks: Set<String> = ["src", "example", "export", "comment", "verse"]

    internal init(_ text: NSString) {
        self.text = text
        let lines = OutlineLine.lines(of: text)
        let blockEnds = Self.blockEnds(in: lines)
        self.lines = lines
        self.blockEnds = blockEnds
        var contentEnd = 0
        var blankLines = 0
        var index = 0
        while index < lines.count {
            let line = lines[index]
            blankLines = line.kind == .blank ? blankLines + 1 : 0
            switch line.kind {
                case .blank:
                    if blankLines == 2 {
                        self.close(at: contentEnd) { $0.isItem == true }
                    }
                case .heading(let level):
                    self.add(line, after: self.close(at: contentEnd) { $0.isItem == true || $0.level >= level })
                case .item(let column, _, _):
                    self.add(line, after: self.close(at: contentEnd) { $0.isItem == true && $0.level >= column })
                case .text(let column), .blockBorder(let column, _, _):
                    self.close(at: contentEnd) { $0.isItem == true && $0.level >= column }
                    index = blockEnds[index, default: index]
            }
            contentEnd = line.kind == .blank ? contentEnd : lines[index].end
            index += 1
        }
        self.close(at: contentEnd) { _ in true }
    }

    // MARK: - Reading

    /// Finishes the open entries that end here. Returns the outermost of them, which is the only one that can be a neighbor of the next.
    @discardableResult
    private mutating func close(at end: Int, where isDone: (OutlineLine.Kind) -> Bool) -> Int? {
        var closed: Int?
        while let last = self.open.last, isDone(self.entries[last].kind) == true {
            self.entries[last].range.length = end - self.entries[last].range.location
            closed = self.open.removeLast()
        }
        return closed
    }

    private mutating func add(_ line: OutlineLine, after closed: Int?) -> Void {
        let parent = line.kind.isItem == true ? self.open.last.flatMap { self.entries[$0].kind.isItem == true ? $0 : nil } : nil
        var entry = Entry(range: NSRange(location: line.start, length: 0), lineEnd: line.end, kind: line.kind, index: self.entries.count, parent: parent)
        if let closed = closed, self.entries[closed].kind.isItem == line.kind.isItem, self.entries[closed].kind.level == line.kind.level {
            entry.previous = closed
            self.entries[closed].next = self.entries.count
        }
        self.open.append(self.entries.count)
        self.entries.append(entry)
    }

    private static func blockEnds(in lines: [OutlineLine]) -> [Int: Int] {
        var ends: [Int: Int] = [:]
        var next: [String: Int] = [:]
        for (index, line) in lines.enumerated().reversed() {
            if case .blockBorder(_, let isStart, let name) = line.kind, Self.verbatimBlocks.contains(name) == true {
                if isStart == true {
                    ends[index] = next[name]
                }
                else {
                    next[name] = index
                }
            }
        }
        return ends
    }

    // MARK: - Moving

    /// The entry whose own line has the whole selection.
    internal func entry(at selection: NSRange) -> Entry? {
        return self.entries.last { $0.range.location <= selection.location }.flatMap { selection.upperBound <= $0.lineEnd ? $0 : nil }
    }

    /// The change that moves an entry with everything below it; nil when there is nowhere to go.
    internal func moving(_ entry: Entry, _ direction: Direction, with selection: NSRange) -> Change? {
        switch direction {
            case .up, .down:
                return self.swapping(entry, direction, with: selection)
            case .left, .right:
                let isInward = direction == .right
                return entry.kind.isItem == true
                    ? self.changingLevel(ofItem: entry, inward: isInward, with: selection) : self.changingLevel(ofHeading: entry, inward: isInward, with: selection)
        }
    }

    /// The change that swaps an entry with its neighbor, with everything below both; nil without one there. The blank lines between and
    /// after them stay where they are, and so do the numbers of a list, so moving back restores every byte.
    private func swapping(_ entry: Entry, _ direction: Direction, with selection: NSRange) -> Change? {
        guard let neighbor = (direction == .up ? entry.previous : entry.next).map({ self.entries[$0] }) else {
            return nil
        }
        let (first, second) = direction == .up ? (neighbor, entry) : (entry, neighbor)
        let between = NSRange(location: first.range.upperBound, length: second.range.location - first.range.upperBound)
        let newFirst = self.source(of: second, numberedAs: first)
        let newSecond = self.source(of: first, numberedAs: second)
        let gap = self.text.substring(with: between)
        let range = NSUnionRange(first.range, second.range)
        let start = direction == .up ? range.location : range.location + (newFirst + gap as NSString).length
        let place = { (location: Int) -> Int in start + self.offset(of: location, in: entry, numberedAs: neighbor) }
        let newStart = place(selection.location)
        return Change(range: range, replacement: newFirst + gap + newSecond, selection: NSRange(location: newStart, length: place(selection.upperBound) - newStart))
    }

    /// An entry's text with the number of another one, when both have one.
    private func source(of entry: Entry, numberedAs other: Entry) -> String {
        let source = self.text.substring(with: entry.range)
        guard let number = entry.kind.number, let newNumber = other.kind.number else {
            return source
        }
        let range = NSRange(location: number.location - entry.range.location, length: number.length)
        return (source as NSString).replacingCharacters(in: range, with: self.text.substring(with: newNumber))
    }

    /// How far a place is from the start of its entry once that has the number of another one.
    private func offset(of location: Int, in entry: Entry, numberedAs other: Entry) -> Int {
        let offset = location - entry.range.location
        guard let number = entry.kind.number, let newNumber = other.kind.number, location > number.location else {
            return offset
        }
        let start = number.location - entry.range.location
        return location >= number.upperBound ? offset + newNumber.length - number.length : min(offset, start + newNumber.length)
    }
}

extension OutlineLine.Kind {
    internal var isItem: Bool {
        if case .item = self {
            return true
        }
        return false
    }

    /// How far in it is: the number of stars, or the column of the bullet or the text.
    internal var level: Int {
        switch self {
            case .blank:
                return 0
            case .heading(let level):
                return level
            case .item(let column, _, _), .text(let column), .blockBorder(let column, _, _):
                return column
        }
    }

    /// The place of an item's bullet or number; empty for anything else.
    internal var bullet: NSRange {
        if case .item(_, let bullet, _) = self {
            return bullet
        }
        return NSRange()
    }

    /// The place of an item's number, if it has one.
    internal var number: NSRange? {
        if case .item(_, let bullet, true) = self {
            return bullet
        }
        return nil
    }
}
