import Foundation

/// The property drawers right below headings, or below their planning lines, which a note leaves out of view. The text keeps them.
///
/// A drawer that isn't there anymore, such as after its heading was deleted, is ordinary text and shows, so nothing gets lost out of sight.
internal struct HeadingDrawers: Equatable {
    internal struct Drawer: Equatable {
        /// The heading's line, without the line break.
        internal fileprivate(set) var heading: NSRange
        /// The line right above the drawer, which is the heading's or its planning line's.
        internal fileprivate(set) var line: NSRange
        /// The drawer's lines, with the line break after them.
        internal fileprivate(set) var hidden: NSRange
    }

    /// In the order of the text.
    internal private(set) var drawers: [Drawer] = []

    internal init() {}

    /// A heading's line, its planning line if there is one, and the drawer. One pattern for all of it, since a note is searched again for many changes.
    private static let pattern = try? NSRegularExpression(
        pattern: #"^(\*+(?: [^\r\n]*)?)(?:(?:\r\n?|\n)([ \t]*(?:SCHEDULED|DEADLINE|CLOSED):[^\r\n]*))?(?:\r\n?|\n)"#
            + #"([ \t]*:PROPERTIES:[ \t]*(?:\r\n?|\n)(?:(?![ \t]*:END:)[ \t]*:\S+:(?:[ \t][^\r\n]*)?(?:\r\n?|\n))*[ \t]*:END:[ \t]*(?:(?:\r\n?|\n)|\z))"#,
        options: [.anchorsMatchLines, .caseInsensitive])

    internal init(in text: NSString) {
        // Most notes have none, and looking for the word is the fastest.
        guard text.range(of: ":PROPERTIES:", options: .caseInsensitive).location != NSNotFound else {
            return
        }
        self.drawers = Self.drawers(in: text, range: NSRange(location: 0, length: text.length))
        // What looks like a heading in source code is only text. Reading the blocks takes longer than all the rest, so only where there are any.
        if self.drawers.isEmpty == false, text.range(of: "#+begin_", options: .caseInsensitive).location != NSNotFound {
            let headings = Set(Outline(text).entries.map(\.range.location))
            self.drawers = self.drawers.filter { headings.contains($0.heading.location) == true }
        }
    }

    // MARK: - Reading

    private static func drawers(in text: NSString, range: NSRange) -> [Drawer] {
        return [Self.pattern].compactMap(\.self).flatMap { $0.matches(in: text as String, range: range) }.map { match in
            let heading = match.range(at: 1)
            let planning = match.range(at: 2)
            return Drawer(heading: heading, line: planning.location == NSNotFound ? heading : planning, hidden: match.range(at: 3))
        }
    }

    /// The drawer whose first line starts here, if it is below a heading.
    internal static func drawer(startingAt start: Int, in text: NSString) -> Drawer? {
        guard start > 0, start < text.length, Self.isDrawerLine(at: start, in: text) == true else {
            return nil
        }
        // Up to two lines above it, and down to the end of its lines.
        let above = text.paragraphRange(for: NSRange(location: start - 1, length: 0)).location
        let first = above > 0 ? text.paragraphRange(for: NSRange(location: above - 1, length: 0)).location : above
        var end = start
        while end < text.length, Self.isDrawerLine(at: end, in: text) == true {
            end = text.paragraphRange(for: NSRange(location: end, length: 0)).upperBound
        }
        return Self.drawers(in: text, range: NSRange(location: first, length: end - first)).first { $0.hidden.location == start }
    }

    /// The drawer whose last line ends here, with its line break, if it is below a heading.
    internal static func drawer(endingAt end: Int, in text: NSString) -> Drawer? {
        var location = end
        while location > 0, Self.isDrawerLine(at: location - 1, in: text) == true {
            location = text.paragraphRange(for: NSRange(location: location - 1, length: 0)).location
        }
        // The lines may be of more than one drawer, or start with a planning line of colons.
        return location == end ? nil : Self.drawer(startingAt: location, in: text).flatMap { $0.hidden.upperBound == end ? $0 : nil }
    }

    /// Whether the first character of a line that shows is a colon, as in all lines of a drawer.
    private static func isDrawerLine(at location: Int, in text: NSString) -> Bool {
        var place = text.paragraphRange(for: NSRange(location: location, length: 0)).location
        while place < text.length, [0x20, 0x09].contains(text.character(at: place)) == true {
            place += 1
        }
        return place < text.length && text.character(at: place) == 0x3A
    }

    // MARK: - Places

    internal var isEmpty: Bool {
        return self.drawers.isEmpty
    }

    /// Whether a line that starts here is left out. TextKit asks for every line, so this is a binary search.
    internal func hidesLine(at location: Int) -> Bool {
        return self.last(startingAtOrBefore: location).map { NSLocationInRange(location, $0.hidden) } == true
    }

    /// The drawer that hides a location. At the end of the text no line shows after a drawer.
    internal func drawer(hiding location: Int, in length: Int) -> Drawer? {
        return self.last(startingAtOrBefore: location).flatMap { NSLocationInRange(location, $0.hidden) == true || location == length && $0.hidden.upperBound == length ? $0 : nil }
    }

    /// The drawer of the heading in whose lines a location is, the planning line included.
    internal func drawer(below location: Int) -> Drawer? {
        return self.drawers.first { $0.heading.location <= location && location <= $0.line.upperBound }
    }

    private func last(startingAtOrBefore location: Int) -> Drawer? {
        var low = 0
        var high = self.drawers.count
        while low < high {
            let middle = (low + high) / 2
            if self.drawers[middle].hidden.location <= location {
                low = middle + 1
            }
            else {
                high = middle
            }
        }
        return low > 0 ? self.drawers[low - 1] : nil
    }

    // MARK: - Following the text

    /// The drawers after a change of the text: `edited` is the changed part as it is now, `delta` how much longer the text got.
    internal func following(_ edited: NSRange, changeInLength delta: Int, in text: NSString) -> HeadingDrawers {
        guard Self.isPlainTyping(edited, changeInLength: delta, in: text) == true else {
            return HeadingDrawers(in: text)
        }
        var result = self
        result.drawers = self.drawers.map { drawer in
            guard drawer.heading.location >= edited.location else {
                return drawer
            }
            var drawer = drawer
            drawer.heading.location += delta
            drawer.line.location += delta
            drawer.hidden.location += delta
            return drawer
        }
        return result
    }

    /// Whether a change can't matter to any drawer: letters typed into a line of text. Then the text needn't be searched.
    private static func isPlainTyping(_ edited: NSRange, changeInLength delta: Int, in text: NSString) -> Bool {
        let line = text.paragraphRange(for: edited)
        guard edited.length == delta, edited.location > line.location, text.rangeOfCharacter(from: .newlines, range: edited).location == NSNotFound else {
            return false
        }
        // A heading, a keyword, a line of a drawer, and one that may be a planning line.
        let start = text.substring(with: NSRange(location: line.location, length: min(line.length, 40))).drop { $0 == " " || $0 == "\t" }
        return start.first.map { "*#:".contains($0) } != true && start.prefix { $0.isLetter == true || $0.isNumber == true || $0 == "_" }.endIndex != start.firstIndex(of: ":")
    }

    // MARK: - IDs

    /// A text without the `:ID:` of every heading for which `isKnown` holds, or that has the one of a heading before it, and without a drawer that has
    /// nothing else in it.
    internal static func removingIDs(from text: String, where isKnown: (String) -> Bool) -> String {
        let result = NSMutableString(string: text)
        var seen = Set<String>()
        var changes: [(range: NSRange, text: String)] = []
        for drawer in HeadingDrawers(in: result).drawers {
            let lines = Array(SourceLines(result.substring(with: drawer.hidden)))
            let kept = lines.filter { line in
                guard let id = line.text.wholeMatch(of: /[ \t]*:ID:[ \t]+(.*?)\s*/.ignoresCase()).map({ String($0.output.1) }) else {
                    return true
                }
                return isKnown(id) == false && seen.insert(id).inserted == true
            }
            if kept.count < lines.count {
                // Only the first and the last line are left of an empty one.
                changes.append((drawer.hidden, kept.count == 2 ? "" : kept.map { $0.text + String(decoding: $0.ending, as: UTF8.self) }.joined()))
            }
        }
        for change in changes.reversed() {
            result.replaceCharacters(in: change.range, with: change.text)
        }
        return result as String
    }
}
