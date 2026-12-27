import AppKit

/// A heading, a list item, or a paragraph of org source, with what shows of it and the formats it has.
@MainActor
internal struct FormattedParagraph {
    /// Two markers and what is between them.
    private struct Pair: Equatable {
        let opening: NSRange
        let closing: NSRange
        /// Nil for a link.
        let format: TextFormat?

        var content: Range<Int> {
            return self.opening.upperBound ..< self.closing.location
        }

        /// Org takes no format inside code and the target of a link without a description.
        var isAtomic: Bool {
            return self.format == .code || self.format == nil && self.opening.length == 2
        }
    }

    /// The markers that stay, and those that go.
    private struct Markup {
        let kept: [Pair]
        private let removed: IndexSet

        init(kept: [Pair], removed: [Pair]) {
            self.kept = kept
            self.removed = removed.reduce(into: IndexSet()) { set, pair in
                set.insert(integersIn: pair.opening.location ..< pair.opening.upperBound)
                set.insert(integersIn: pair.closing.location ..< pair.closing.upperBound)
            }
        }

        func isRemoved(_ location: Int) -> Bool {
            return self.removed.contains(location)
        }

        /// The location before the removed markers that end at a location.
        func start(of location: Int) -> Int {
            var location = location
            while self.isRemoved(location - 1) == true {
                location -= 1
            }
            return location
        }

        /// The location after the removed markers that start at a location.
        func end(of location: Int) -> Int {
            var location = location
            while self.isRemoved(location) == true {
                location += 1
            }
            return location
        }
    }

    /// A changed paragraph, and where each of the old one's characters went.
    internal struct Changed {
        internal let string: String
        fileprivate let places: [Int]

        internal func place(of location: Int) -> Int {
            return self.places[location]
        }
    }

    private static let styler = NoteStyler(settings: .standard)

    internal let string: NSString
    /// Where the paragraph starts in the note.
    internal let start: Int
    private let pairs: [Pair]
    /// The locations of the characters that can have a format, by line.
    private let lines: [[Int]]

    internal var end: Int {
        return self.start + self.string.length
    }

    internal init(string: NSString, start: Int) {
        self.string = string
        self.start = start
        let styled = NSMutableAttributedString(attributedString: Self.styler.styled(string as String))
        let hidden = HiddenText(text: styled)
        let pieces = hidden.pieces(in: NSRange(location: 0, length: string.length))
        self.pairs = pieces.compactMap { closing in
            guard let opening = pieces.first(where: { $0.markup === closing.markup.opening }) else {
                return nil
            }
            let marker = string.substring(with: closing.range).first
            return Pair(opening: opening.range, closing: closing.range, format: closing.markup.kind == .emphasis ? marker.flatMap(TextFormat.init(marker:)) : nil)
        }
        var lines: [[Int]] = []
        var location = 0
        while location < string.length {
            let line = string.paragraphRange(for: NSRange(location: location, length: 0))
            lines.append(Self.text(of: line, in: string).filter { hidden.isHidden(at: $0) == false })
            location = line.upperBound
        }
        self.lines = lines
    }

    /// A line without its stars, keyword, bullet, checkbox, and tags.
    private static func text(of line: NSRange, in string: NSString) -> Range<Int> {
        let source = string.substring(with: line)
        let prefix = source.utf16.count - source.trimmingPrefix(#/\*+ +(?:(?:TODO|DONE) +)?|[ \t]*(?:(?:[-+*]|\d+[.)])[ \t]+(?:\[[ xX-]\][ \t]+)?)?/#).utf16.count
        let isHeading = source.prefixMatch(of: #/\*+ /#) != nil
        let tags = isHeading == true ? source.firstMatch(of: /[ \t]+:[\w@:]+:\s*$/).map { $0.output.utf16.count } ?? 0 : 0
        let lineEnd = source.reversed().prefix(while: \.isNewline).reduce(0) { $0 + $1.utf16.count }
        let start = line.location + prefix
        return start ..< max(start, line.upperBound - max(tags, lineEnd))
    }

    // MARK: - Characters

    /// The whole character at a location, whose second half is another location.
    private func character(at location: Int) -> Character {
        return Character(self.string.substring(with: self.string.rangeOfComposedCharacterSequence(at: location)))
    }

    private func isSpace(_ location: Int) -> Bool {
        return self.character(at: location).isWhitespace
    }

    private func isWord(_ location: Int) -> Bool {
        let character = self.character(at: location)
        return character.isLetter == true || character.isNumber == true
    }

    /// The characters of a selection that show, or the one beside the caret.
    internal func shown(in selection: NSRange) -> [Int] {
        let shown = self.lines.joined()
        let range = selection.location - self.start ..< selection.upperBound - self.start
        guard range.isEmpty == true else {
            return shown.filter(range.contains)
        }
        return (shown.last { $0 < range.lowerBound } ?? shown.first).map { [$0] } ?? []
    }

    /// The characters a format applies to: the selected ones, or the word at the caret, in whole words and without white space at the ends of
    /// lines.
    internal func target(of selection: NSRange) -> Set<Int> {
        let range = selection.location - self.start ..< selection.upperBound - self.start
        var target: Set<Int> = []
        for line in self.lines {
            guard var words = range.isEmpty == true ? self.word(at: range.lowerBound, in: line) : self.words(in: range, of: line) else {
                continue
            }
            while words.lowerBound > 0, self.isBorder(line[words.lowerBound - 1], before: line[words.lowerBound]) == false {
                words = words.lowerBound - 1 ... words.upperBound
            }
            while words.upperBound < line.count - 1, self.isBorder(line[words.upperBound + 1], after: line[words.upperBound]) == false {
                words = words.lowerBound ... words.upperBound + 1
            }
            target.formUnion(line[words])
        }
        return target
    }

    /// The indices of a selection's characters in a line, without white space at its ends.
    private func words(in range: Range<Int>, of line: [Int]) -> ClosedRange<Int>? {
        let selected = line.indices.filter { range.contains(line[$0]) == true && self.isSpace(line[$0]) == false }
        return selected.first.flatMap { first in selected.last.map { first ... $0 } }
    }

    /// The index of the letter right after or before the caret, next to markers or not.
    private func word(at caret: Int, in line: [Int]) -> ClosedRange<Int>? {
        let after = line.firstIndex { $0 >= caret }.flatMap { self.isWord(line[$0]) == true && self.areMarkers(caret ..< line[$0]) == true ? $0 : nil }
        let before = line.lastIndex { $0 < caret }.flatMap { self.isWord(line[$0]) == true && self.areMarkers(line[$0] + 1 ..< caret) == true ? $0 : nil }
        return (after ?? before).map { $0 ... $0 }
    }

    private func areMarkers(_ range: Range<Int>) -> Bool {
        return range.allSatisfy { location in self.pairs.contains { NSLocationInRange(location, $0.opening) || NSLocationInRange(location, $0.closing) } }
    }

    /// Whether markers can stand between two characters, the first outside of them.
    private func isBorder(_ outside: Int, before location: Int) -> Bool {
        return TextFormat.canOpen(after: self.character(at: outside)) == true && self.isInOneAtom(outside, location) == false
    }

    private func isBorder(_ outside: Int, after location: Int) -> Bool {
        return TextFormat.canClose(before: self.character(at: outside)) == true && self.isInOneAtom(location, outside) == false
    }

    private func isInOneAtom(_ first: Int, _ second: Int) -> Bool {
        return self.pairs.contains { $0.isAtomic == true && $0.content.contains(first) == true && $0.content.contains(second) == true }
    }

    // MARK: - Formats

    /// Whether the characters have a format. Letters and digits decide, since org can't take in all punctuation beside a word.
    internal func has(_ format: TextFormat, at target: Set<Int>) -> Bool {
        let formatted = self.pairs.filter { $0.format == format }
        let letters = target.filter(self.isWord)
        return (letters.isEmpty == true ? target : letters).allSatisfy { location in
            return self.isSpace(location) == true || formatted.contains { $0.content.contains(location) }
        }
    }

    /// The paragraph with a format turned on or off for these characters; nil when org would read it differently.
    internal func setting(_ format: TextFormat, isOn: Bool, at target: Set<Int>) -> Changed? {
        // The format's own markers go where they touch the target, and are set anew.
        var removed = self.pairs.filter { $0.format == format && $0.content.contains(where: target.contains) == true }
        let formatted = Set(removed.flatMap(\.content))
        let wanted = isOn == true ? formatted.union(target) : formatted.subtracting(target)
        if format == .code, isOn == true {
            removed += self.pairs.filter { $0.format != nil && $0.format != .code && $0.content.contains(where: target.contains) == true }
        }
        let markup = Markup(kept: self.pairs.filter { removed.contains($0) == false }, removed: removed)
        let runs = self.lines.flatMap { line in self.runs(of: wanted, in: line, around: markup) }
        let changed = self.string(around: runs, marker: String(format.rawValue), markup: markup)
        // Whatever the rules above missed, org decides.
        let result = FormattedParagraph(string: changed.string as NSString, start: self.start)
        let expected = Set(self.lines.joined()).filter { location in
            self.isSpace(location) == false && (runs.contains { $0.contains(location) } || markup.kept.contains { $0.format == format && $0.content.contains(location) })
        }
        let isSame = self.lines.joined().allSatisfy { location in
            self.isSpace(location) == true || result.has(format, at: [changed.place(of: location)]) == expected.contains(location)
        }
        let isShown = result.lines.map(\.count) == self.lines.map(\.count)
        return isSame == true && isShown == true ? changed : nil
    }

    /// The pieces of a line that get markers around them: none starts or ends inside other markup but goes on outside, and each is where org
    /// takes markers.
    private func runs(of wanted: Set<Int>, in line: [Int], around markup: Markup) -> [ClosedRange<Int>] {
        var runs: [[Int]] = []
        var previous: Int?
        for location in line {
            guard wanted.contains(location) == true else {
                previous = nil
                continue
            }
            let isSplit = previous.map { previous in
                return markup.kept.contains { pair in
                    // Markup that is wanted as a whole goes inside the new markers.
                    let isCut = line.contains { pair.content.contains($0) == true && wanted.contains($0) == false }
                    return isCut == true && pair.content.contains(previous) != pair.content.contains(location)
                }
            }
            if isSplit == false {
                runs[runs.count - 1].append(location)
            }
            else {
                runs.append([location])
            }
            previous = location
        }
        return runs.compactMap { run in
            let first = run.first { self.canOpen(at: $0, in: line, markup: markup) }
            let last = run.last { self.canClose(after: $0, in: line, markup: markup) }
            return first.flatMap { first in last.flatMap { first <= $0 ? first ... $0 : nil } }
        }
    }

    private func canOpen(at location: Int, in line: [Int], markup: Markup) -> Bool {
        guard self.isSpace(location) == false else {
            return false
        }
        let start = markup.start(of: location)
        guard let previous = line.last(where: { $0 < location }), markup.kept.contains(where: { $0.content.lowerBound == start }) == false else {
            return true
        }
        return markup.kept.contains { $0.closing.upperBound == start } == false && TextFormat.canOpen(after: self.character(at: previous)) == true
    }

    private func canClose(after location: Int, in line: [Int], markup: Markup) -> Bool {
        guard self.isSpace(location) == false else {
            return false
        }
        let end = markup.end(of: self.string.rangeOfComposedCharacterSequence(at: location).upperBound)
        guard let next = line.first(where: { $0 >= end }), markup.kept.contains(where: { $0.content.upperBound == end }) == false else {
            return true
        }
        return markup.kept.contains { $0.opening.location == end } == false && TextFormat.canClose(before: self.character(at: next)) == true
    }

    /// The source without the removed markers, and with new ones around the runs and the markup that is inside them as a whole.
    private func string(around runs: [ClosedRange<Int>], marker: String, markup: Markup) -> Changed {
        let shown = self.lines.joined()
        var markers: [Int: String] = [:]
        for run in runs {
            func isInside(_ pair: Pair) -> Bool {
                return shown.allSatisfy { pair.content.contains($0) == false || run.contains($0) == true }
            }
            var start = markup.start(of: run.lowerBound)
            while let pair = markup.kept.first(where: { $0.content.lowerBound == start && isInside($0) == true }) {
                start = markup.start(of: pair.opening.location)
            }
            var end = markup.end(of: self.string.rangeOfComposedCharacterSequence(at: run.upperBound).upperBound)
            while let pair = markup.kept.first(where: { $0.content.upperBound == end && isInside($0) == true }) {
                end = markup.end(of: pair.closing.upperBound)
            }
            markers[start, default: ""] += marker
            markers[end, default: ""] = marker + markers[end, default: ""]
        }
        // In UTF-16 units, so the halves of an emoji stay together.
        var units: [unichar] = []
        var places: [Int] = []
        for location in 0 ... self.string.length {
            units += Array((markers[location] ?? "").utf16)
            places.append(units.count)
            if location < self.string.length, markup.isRemoved(location) == false {
                units.append(self.string.character(at: location))
            }
        }
        return Changed(string: String(decoding: units, as: UTF16.self), places: places)
    }
}
