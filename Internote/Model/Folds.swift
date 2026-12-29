import Foundation

/// The folded headings of a text. The text keeps what they hide; only the view leaves it out.
///
/// A fold follows its heading through every change of the text, also when it moves or changes its level, as long as what it hides stays the
/// same. Any change to that opens it, so nothing ever changes out of sight.
internal struct Folds: Equatable {
    internal struct Fold: Equatable {
        /// The heading's line, without the line break.
        internal fileprivate(set) var heading: NSRange
        /// The lines below it.
        internal fileprivate(set) var hidden: NSRange
        fileprivate let title: String
        fileprivate let fingerprint: Int

        /// The heading's line and all it hides.
        internal var whole: NSRange {
            return NSUnionRange(self.heading, self.hidden)
        }
    }

    /// In the order of the text, also those inside others.
    private var folds: [Fold] = [] {
        didSet {
            self.shown = self.folds.reduce(into: []) { shown, fold in
                if fold.heading.location >= shown.last?.whole.upperBound ?? 0 {
                    shown.append(fold)
                }
            }
        }
    }
    /// The folds whose heading shows.
    internal private(set) var shown: [Fold] = []

    internal var isEmpty: Bool {
        return self.folds.isEmpty
    }

    // MARK: - Places

    /// The fold that hides a location. The end of the text is hidden with the last lines.
    internal func fold(hiding location: Int, in length: Int) -> Fold? {
        let fold = self.shown[..<self.count(startingBefore: location)].last
        return fold.flatMap { location > $0.heading.upperBound && (location < $0.hidden.upperBound || $0.hidden.upperBound == length) ? $0 : nil }
    }

    /// Whether a line that starts here is left out. TextKit asks for every line, so this is a binary search.
    internal func hidesLine(at location: Int) -> Bool {
        return self.shown[..<self.count(startingBefore: location)].last.map { NSLocationInRange(location, $0.hidden) } == true
    }

    /// The fold whose heading's line has a location.
    internal func fold(withHeadingAt location: Int) -> Fold? {
        return self.shown.first { $0.heading.location <= location && location <= $0.heading.upperBound }
    }

    private func count(startingBefore location: Int) -> Int {
        var low = 0
        var high = self.shown.count
        while low < high {
            let middle = (low + high) / 2
            if self.shown[middle].heading.location < location {
                low = middle + 1
            }
            else {
                high = middle
            }
        }
        return low
    }

    // MARK: - Folding

    /// Opens a folded heading, with the headings right below it folded, or folds an open one.
    internal func togglingLevel(of heading: Outline.Entry, in outline: Outline) -> Folds {
        var result = self
        if self.isFolded(heading) == true {
            result.remove([heading])
            result.add(outline.children(of: heading), in: outline)
        }
        else {
            result.add([heading], in: outline)
        }
        return result
    }

    /// Opens a heading and everything below it when anything there is folded, or folds all of it.
    internal func togglingSection(of heading: Outline.Entry, in outline: Outline) -> Folds {
        let headings = [heading] + outline.subheadings(of: heading)
        var result = self
        if headings.contains(where: self.isFolded) == true {
            result.remove(headings)
        }
        else {
            result.add(headings, in: outline)
        }
        return result
    }

    /// Without the folds that hide a location.
    internal func revealing(_ location: Int) -> Folds {
        var result = self
        result.folds = self.folds.filter { NSLocationInRange(location, $0.hidden) == false }
        return result
    }

    private func isFolded(_ heading: Outline.Entry) -> Bool {
        return self.folds.contains { $0.heading.location == heading.range.location }
    }

    private mutating func remove(_ headings: [Outline.Entry]) -> Void {
        let locations = Set(headings.map(\.range.location))
        self.folds = self.folds.filter { locations.contains($0.heading.location) == false }
    }

    /// Folds the headings that have anything to hide.
    private mutating func add(_ headings: [Outline.Entry], in outline: Outline) -> Void {
        let new = headings.filter { self.isFolded($0) == false }.compactMap { Self.fold($0, in: outline) }
        self.folds = (self.folds + new).sorted { $0.heading.location < $1.heading.location }
    }

    private static func fold(_ heading: Outline.Entry, in outline: Outline) -> Fold? {
        return outline.foldableBody(of: heading).map { body in
            let line = NSRange(location: heading.range.location, length: heading.lineEnd - heading.range.location)
            return Fold(heading: line, hidden: body, title: outline.title(of: heading), fingerprint: outline.fingerprint(of: heading))
        }
    }

    // MARK: - Following the text

    /// The folds after a change of the text: `edited` is the changed part as it is now, `delta` how much longer the text got.
    internal func following(_ edited: NSRange, changeInLength delta: Int, in text: NSString) -> Folds {
        guard self.isEmpty == false else {
            return self
        }
        var result = self
        result.folds = self.folds.map { fold in
            var fold = fold
            fold.heading.location = Self.location(fold.heading.location, after: edited, changeInLength: delta)
            fold.hidden.location = Self.location(fold.hidden.location, after: edited, changeInLength: delta)
            return fold
        }
        return self.isPlainTyping(edited, changeInLength: delta, in: text) == true ? result : result.restored(in: Outline(text))
    }

    private static func location(_ location: Int, after edited: NSRange, changeInLength delta: Int) -> Int {
        return location >= edited.upperBound - delta ? location + delta : min(location, edited.upperBound)
    }

    /// Whether a change can't matter to any heading or block: something typed into a line that is neither, and not at its start. Then the
    /// text needn't be read again, which takes longer than typing should.
    private func isPlainTyping(_ edited: NSRange, changeInLength delta: Int, in text: NSString) -> Bool {
        let line = text.paragraphRange(for: edited)
        let isInsertion = edited.length == delta && edited.location > line.location && text.rangeOfCharacter(from: .newlines, range: edited).location == NSNotFound
        guard isInsertion == true, self.fold(hiding: edited.location, in: text.length) == nil else {
            return false
        }
        return text.substring(with: line).prefixMatch(of: /\*|\s*#/) == nil
    }

    /// The folds a text still has: for each its heading, first by its title and what it hides, and then by its place when only the title
    /// changed.
    internal func restored(in outline: Outline) -> Folds {
        let headings = Dictionary(grouping: outline.entries.filter { $0.kind.isItem == false }, by: outline.title(of:))
        var used: Set<Int> = []
        var result = Folds()
        result.folds = self.folds.compactMap { fold -> Fold? in
            let same = headings[fold.title, default: []].filter { used.contains($0.index) == false && outline.fingerprint(of: $0) == fold.fingerprint }
            let nearest = same.min { abs($0.range.location - fold.heading.location) < abs($1.range.location - fold.heading.location) }
            let renamed = outline.heading(at: fold.heading.location).flatMap { outline.fingerprint(of: $0) == fold.fingerprint && used.contains($0.index) == false ? $0 : nil }
            guard let heading = nearest ?? renamed else {
                return nil
            }
            used.insert(heading.index)
            return Self.fold(heading, in: outline)
        }.sorted { $0.heading.location < $1.heading.location }
        return result
    }
}
