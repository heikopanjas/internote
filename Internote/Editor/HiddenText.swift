import AppKit

/// Finds a way around the markup a styled text hides (`HiddenMarkup`), so moving, typing, deleting, and copying work on what the
/// user sees while the text stays the note's source.
///
/// Every function only reads the text. In a text without hidden markup, such as a note's source, everything stays as it is.
@MainActor
internal struct HiddenText {
    /// A piece of hidden markup and where it is.
    internal struct Piece {
        internal let markup: HiddenMarkup
        internal let range: NSRange
    }

    /// A replacement in the text, and where the caret goes.
    internal struct Edit: Equatable {
        internal let range: NSRange
        internal let replacement: String
        internal let caret: Int

        /// Whether this is another change than the one asked for.
        internal func changes(_ range: NSRange, with replacement: String) -> Bool {
            return self.range != range || self.replacement != replacement
        }
    }

    internal let text: NSMutableAttributedString

    private var string: NSString {
        return self.text.mutableString
    }

    // MARK: - Pieces

    /// The hidden markup in a range, in order.
    internal func pieces(in range: NSRange) -> [Piece] {
        var pieces: [Piece] = []
        let whole = NSRange(location: 0, length: self.text.length)
        self.text.enumerateAttribute(NoteStyler.hiddenMarkerAttribute, in: range) { value, found, _ in
            if let markup = value as? HiddenMarkup {
                // Whole pieces, also at the range's edges.
                var piece = NSRange()
                self.text.attribute(NoteStyler.hiddenMarkerAttribute, at: found.location, longestEffectiveRange: &piece, in: whole)
                pieces.append(Piece(markup: markup, range: piece))
            }
        }
        return pieces
    }

    private func markup(at location: Int) -> HiddenMarkup? {
        guard location >= 0, location < self.text.length else {
            return nil
        }
        return self.text.attribute(NoteStyler.hiddenMarkerAttribute, at: location, effectiveRange: nil) as? HiddenMarkup
    }

    internal func isHidden(at location: Int) -> Bool {
        return self.markup(at: location) != nil
    }

    /// All hidden markup that touches a location, which looks like one place; empty at the location without any.
    internal func run(at location: Int) -> NSRange {
        var start = location
        while self.isHidden(at: start - 1) == true {
            start -= 1
        }
        var end = location
        while self.isHidden(at: end) == true {
            end += 1
        }
        return NSRange(location: start, length: end - start)
    }

    /// How many characters of a range show.
    internal func visibleLength(of range: NSRange) -> Int {
        return self.pieces(in: range).reduce(range.length) { $0 - NSIntersectionRange($1.range, range).length }
    }

    // MARK: - The caret

    /// The one place of the caret where a location shows: after a heading's stars, a checkbox, and markup that ends there, and before
    /// markup that starts there.
    internal func caret(at location: Int) -> Int {
        let run = self.run(at: location)
        guard run.length > 0 else {
            return location
        }
        return self.pieces(in: run).first(where: Self.isOpening)?.range.location ?? run.upperBound
    }

    private static func isOpening(_ piece: Piece) -> Bool {
        switch piece.markup.kind {
            case .emphasis, .link:
                return piece.markup.opening == nil
            case .bullet:
                // Spaces typed before the bullet nest its item.
                return true
            case .heading, .checkbox:
                return false
        }
    }

    /// Where text typed at a location goes. Org takes emphasis only between white space and punctuation, so letters go inside it and
    /// everything else outside. A new line at a heading's start goes above the heading, and text before a checkbox after it, since only
    /// white space can come before a list item.
    internal func insertion(of typed: String, at location: Int) -> Int {
        let run = self.run(at: location)
        let pieces = self.pieces(in: run)
        guard let first = pieces.first, let character = typed.first else {
            return location
        }
        if character.isNewline == true, first.markup.kind == .heading {
            return run.location
        }
        if first.markup.kind == .bullet, character.isWhitespace == false {
            return self.character(at: run.upperBound + 3).upperBound
        }
        if character.isLetter == true || character.isNumber == true {
            let emphasis = pieces.filter { $0.markup.kind == .emphasis }
            if let closing = emphasis.first(where: { Self.isOpening($0) == false }) {
                return closing.range.location
            }
            if let opening = emphasis.last {
                return opening.range.upperBound
            }
        }
        return self.caret(at: location)
    }

    /// Whether typing a character can end markup, which then hides.
    internal static func isMarker(_ typed: String) -> Bool {
        return typed.utf16.last.map { NoteStyler.markerCharacters.contains($0) == true || $0 == 0x5D } == true
    }

    // MARK: - Characters

    /// The character that shows before a location; empty at the start of the text.
    internal func character(before location: Int) -> NSRange {
        let end = self.run(at: location).location
        guard end > 0 else {
            return NSRange(location: 0, length: 0)
        }
        return self.character(at: end - 1)
    }

    /// The character that shows after a location; empty at the end of the text.
    internal func character(after location: Int) -> NSRange {
        let start = self.run(at: location).upperBound
        guard start < self.text.length else {
            return NSRange(location: start, length: 0)
        }
        return self.character(at: start)
    }

    /// The whole character at a location; the two halves of a Windows line ending are one.
    private func character(at location: Int) -> NSRange {
        let range = self.string.rangeOfComposedCharacterSequence(at: location)
        let pair = NSRange(location: self.string.character(at: location) == 0x0A ? location - 1 : location, length: 2)
        return pair.location >= 0 && pair.upperBound <= self.text.length && self.string.substring(with: pair) == "\r\n" ? pair : range
    }

    /// The checkbox, with its hidden bullet, or the drawn bullet right before a location, with the space after it, which Backspace removes at once; nil when
    /// there is neither.
    internal func listMarkup(before location: Int) -> NSRange? {
        var end = location
        while end > 0, [0x20, 0x09].contains(self.string.character(at: end - 1)) == true {
            end -= 1
        }
        guard end > 0, end < location else {
            return nil
        }
        if self.markup(at: end - 1)?.kind == .checkbox {
            let start = self.run(at: end - 3).location
            return NSRange(location: start, length: location - start)
        }
        guard case .bullet? = self.text.attribute(NoteStyler.listMarkerAttribute, at: end - 1, effectiveRange: nil) as? ListMarker else {
            return nil
        }
        return NSRange(location: end - 1, length: location - end + 1)
    }

    // MARK: - Editing

    /// The replacement of what shows in a range: markup goes only when nothing it marks is left, so no half of a pair stays behind,
    /// and text that replaces all of the marked text stays marked. A heading's stars go with its whole line, or when its line is
    /// joined to the one before.
    internal func edit(_ range: NSRange, with replacement: String) -> Edit {
        let startsLine = self.startsLine(range, with: replacement)
        let end = self.run(at: range.upperBound)
        if startsLine == false, let bullet = self.pieces(in: end).first, bullet.markup.kind == .bullet, self.string.character(at: range.upperBound - 1) == 0x0A {
            // The item joins the line before it, so its checkbox goes too.
            return self.edit(NSUnionRange(range, self.checkbox(after: bullet)), with: replacement)
        }
        let start = self.run(at: range.location)
        var whole = NSUnionRange(range, NSUnionRange(start, end))
        let pieces = self.pieces(in: whole)
        guard pieces.isEmpty == false else {
            return Edit(range: range, replacement: replacement, caret: range.location + (replacement as NSString).length)
        }
        var before = ""
        var after = ""
        for piece in pieces {
            let source = self.string.substring(with: piece.range)
            switch piece.markup.kind {
                case .heading:
                    let line = self.string.paragraphRange(for: piece.range)
                    let title = NSRange(location: piece.range.upperBound, length: line.upperBound - piece.range.upperBound)
                    let isGone = self.endsLine(line) == true && self.shows(title, outside: range) == false
                    if isGone == true || line.location > range.location && startsLine == false {
                        continue
                    }
                    else if line.location > range.location {
                        after += source
                    }
                    else {
                        before += source
                    }
                case .bullet:
                    // The bullet goes with its checkbox.
                    if NSLocationInRange(piece.range.upperBound, range) == false {
                        after += source
                    }
                case .checkbox:
                    // The rest of a checkbox goes with its first character.
                    if NSLocationInRange(piece.range.location - 1, range) == false {
                        before += source
                    }
                case .emphasis, .link:
                    let content = self.content(of: piece)
                    let isInside = content.map { self.shows(range, outside: $0) == false } == true
                    let isEmptied = content.map { self.shows($0, outside: range) == false } == true
                    if isEmptied == true && (isInside == false || replacement.isEmpty == true) {
                        continue
                    }
                    if Self.isOpening(piece) == isInside {
                        before += source
                    }
                    else {
                        after += source
                    }
            }
        }
        var result = (before + replacement + after) as NSString
        var caret = whole.location + ((before + replacement) as NSString).length
        // Markup that stays in its place isn't replaced.
        while whole.location < range.location, result.length > 0, result.character(at: 0) == self.string.character(at: whole.location) {
            result = result.substring(from: 1) as NSString
            whole = NSRange(location: whole.location + 1, length: whole.length - 1)
        }
        while whole.upperBound > range.upperBound, result.length > 0, result.character(at: result.length - 1) == self.string.character(at: whole.upperBound - 1) {
            result = result.substring(to: result.length - 1) as NSString
            whole.length -= 1
        }
        caret = min(max(caret, whole.location), whole.location + result.length)
        return Edit(range: whole, replacement: result as String, caret: caret)
    }

    /// Whether what comes after a change starts a line that shows nothing before it.
    private func startsLine(_ range: NSRange, with replacement: String) -> Bool {
        guard let last = replacement.last else {
            let line = self.string.paragraphRange(for: NSRange(location: range.location, length: 0)).location
            return self.visibleLength(of: NSRange(location: line, length: range.location - line)) == 0
        }
        return last.isNewline
    }

    /// A hidden bullet with its checkbox and the space after it.
    private func checkbox(after bullet: Piece) -> NSRange {
        return NSUnionRange(bullet.range, self.character(at: bullet.range.upperBound + 3))
    }

    /// The source of what shows in a range, for copying: markup goes along when everything it marks is in the range.
    internal func source(of range: NSRange) -> String {
        let whole = NSUnionRange(range, NSUnionRange(self.run(at: range.location), self.run(at: range.upperBound)))
        var source = ""
        var location = range.location
        for piece in self.pieces(in: whole) {
            if piece.range.location > location {
                source += self.string.substring(with: NSRange(location: location, length: min(piece.range.location, range.upperBound) - location))
            }
            if self.isWhole(piece, in: range) == true {
                source += self.string.substring(with: piece.range)
            }
            location = max(location, piece.range.upperBound)
        }
        return location < range.upperBound ? source + self.string.substring(with: NSRange(location: location, length: range.upperBound - location)) : source
    }

    /// Whether everything a piece marks is in a range. A heading counts from its first character on when the range starts before it.
    private func isWhole(_ piece: Piece, in range: NSRange) -> Bool {
        switch piece.markup.kind {
            case .heading:
                let line = self.string.paragraphRange(for: piece.range)
                let title = NSRange(location: piece.range.upperBound, length: line.upperBound - piece.range.upperBound)
                return range.location < line.location && range.upperBound > piece.range.upperBound || self.shows(title, outside: range) == false
            case .bullet:
                return NSLocationInRange(piece.range.upperBound, range)
            case .checkbox:
                return NSLocationInRange(piece.range.location - 1, range)
            case .emphasis, .link:
                return self.content(of: piece).map { self.shows($0, outside: range) == false } == true
        }
    }

    /// What a piece of emphasis or a link marks, together with its other piece; nil when that one is missing.
    private func content(of piece: Piece) -> NSRange? {
        var content: NSRange?
        if let opening = piece.markup.opening {
            let before = NSRange(location: 0, length: piece.range.location)
            self.text.enumerateAttribute(NoteStyler.hiddenMarkerAttribute, in: before, options: .reverse) { value, range, stop in
                if value as? HiddenMarkup === opening {
                    content = NSRange(location: range.upperBound, length: piece.range.location - range.upperBound)
                    stop.pointee = true
                }
            }
            return content
        }
        let after = NSRange(location: piece.range.upperBound, length: self.text.length - piece.range.upperBound)
        self.text.enumerateAttribute(NoteStyler.hiddenMarkerAttribute, in: after) { value, range, stop in
            if let markup = value as? HiddenMarkup, markup.opening === piece.markup {
                content = NSRange(location: piece.range.upperBound, length: range.location - piece.range.upperBound)
                stop.pointee = true
            }
        }
        return content
    }

    /// Whether anything of a range shows outside another one.
    private func shows(_ range: NSRange, outside other: NSRange) -> Bool {
        let shared = NSIntersectionRange(range, other)
        return self.visibleLength(of: range) > (shared.length > 0 ? self.visibleLength(of: shared) : 0)
    }

    private func endsLine(_ line: NSRange) -> Bool {
        return line.length > 0 && self.string.character(at: line.upperBound - 1) == 0x0A
    }
}
