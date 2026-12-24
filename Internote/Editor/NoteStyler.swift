import AppKit
import IntertextCore
import IntertextPresentation
import IntertextStyle
import IntertextText

/// Styles the editor's text, the note's source from its body on, with the presentation Intertext built from that source.
///
/// Each block's lines get the block's font and paragraph style, the text of its runs their own style, and everything around
/// them, such as heading stars, list markers, and link brackets, stays visible in the block's font, dimmed. Inline emphasis
/// markers (`/`, `*`, `_`, `+`, `=`, `~` right around the text they mark) are hidden, as Emacs's `org-hide-emphasis-markers`
/// hides them; they keep `hiddenMarkerAttribute`, so the editor can show them on the caret's line.
/// Text no block covers, such as blank lines and comments, is dimmed body text. `TODO` keywords get the accent color, `DONE`
/// is dimmed, and checkboxes are links the editor handles. Mentions of contexts and tags get the accent color.
@MainActor
internal struct NoteStyler {
    /// The link of a checkbox: the text view reports a click on it to its delegate, without a mouse handler of the app's own.
    internal static let checkboxLink = "internote-checkbox:"
    /// The attributes the styler owns; it removes them before styling, so others, such as marked text's underline, stay.
    internal static let keys: [NSAttributedString.Key] = [
        .font, .foregroundColor, .paragraphStyle, .kern, .ligature, .link, .obliqueness, .underlineStyle, .strikethroughStyle,
        NotesTypography.languageAttribute, NoteStyler.hiddenMarkerAttribute
    ]
    /// Marks a hidden emphasis marker; its value is the font the marker shows in when the editor reveals it.
    internal static let hiddenMarkerAttribute = NSAttributedString.Key("internote.hiddenMarker")
    /// The characters that mark inline emphasis, code, and verbatim text in org.
    internal static let markerCharacters: Set<unichar> = Set("/*_+=~".utf16)
    /// A font too small to see, for hidden markers.
    internal static let hiddenFont = NSFont.systemFont(ofSize: 0.01)

    internal let typography: NotesTypography
    internal let theme: Theme
    /// The note's `#+LANGUAGE:`, for hyphenation.
    internal var language: String?

    internal init(typography: NotesTypography = NotesTypography(), theme: Theme, language: String? = nil) {
        self.typography = typography
        self.theme = theme
        self.language = language
    }

    /// The attributes of text no block covers.
    internal var baseAttributes: [NSAttributedString.Key: Any] {
        let style = self.theme.rules.filter { $0.selector == .document }.reduce(TextStyle.builtInDefault) { $1.textStyle.applied(to: $0) }
        var attributes = self.typography.attributes(text: style, block: BlockStyle(), language: self.language)
        attributes[.foregroundColor] = NSColor.secondaryLabelColor
        return attributes
    }

    /// The attributes of a paragraph's text, for typing into an empty text.
    internal var paragraphAttributes: [NSAttributedString.Key: Any] {
        return self.styled("x").attributes(at: 0, effectiveRange: nil)
    }

    /// A whole note's source, styled, as the editor would show it with a body starting at the top; for previews.
    internal func styled(_ source: String) -> NSAttributedString {
        let text = NSMutableAttributedString(string: source)
        self.style(text)
        return text
    }

    /// Styles all of a text that is no note of the library yet, such as a draft.
    internal func style(_ text: NSMutableAttributedString) {
        let identity = SourceIdentity(uri: URL(filePath: "/draft.org"), format: .org, language: nil)
        let document = SourceDocument(identity: identity, text: TextSnapshot(text.string))
        self.style(text, in: NSRange(location: 0, length: text.length), bodyStart: 0, snapshot: DocumentAnalyzer(theme: self.theme).analyze(document))
    }

    /// Styles the paragraphs `range` touches in `text`, which shows the snapshot's source from `bodyStart` on. `blocks` are
    /// the indices of the blocks that may lie there; every block when nil.
    internal func style(_ text: NSMutableAttributedString, in range: NSRange, bodyStart: Int, snapshot: PresentationSnapshot, blocks: Range<Int>? = nil) {
        let string = text.mutableString
        let region = string.paragraphRange(for: range)
        let map = SourceMap(text: string, range: region, sourceStart: bodyStart + SourceMap.utf8Length(of: string, in: NSRange(location: 0, length: region.location)))
        text.beginEditing()
        for key in Self.keys {
            text.removeAttribute(key, range: region)
        }
        text.addAttributes(self.baseAttributes, range: region)
        for index in blocks ?? 0 ..< snapshot.blockCount {
            if let block = snapshot.block(at: index), let source = block.source, source.lowerBound <= map.source.upperBound, source.upperBound >= map.source.lowerBound {
                self.style(block, source: source, in: text, map: map)
            }
        }
        text.endEditing()
    }

    private func style(_ block: PresentationBlock, source: Range<Int>, in text: NSMutableAttributedString, map: SourceMap) {
        let string = text.mutableString
        let lines = string.paragraphRange(for: map.range(forSource: source))
        var attributes = self.typography.attributes(text: block.textStyle, block: block.blockStyle, language: self.language)
        attributes[.foregroundColor] = NSColor.secondaryLabelColor
        attributes[.paragraphStyle] = nil
        text.addAttributes(attributes, range: lines)
        self.styleParagraphs(of: block, in: lines, text: text)
        let checkbox = Self.checkbox(of: block)
        for run in block.runs {
            var runAttributes = self.typography.attributes(for: run, in: block, language: self.language)
            runAttributes[.paragraphStyle] = nil
            if checkbox == .checked {
                runAttributes[.foregroundColor] = NSColor.secondaryLabelColor
            }
            if case .link(let destination, _)? = run.decorations.first(where: Self.isLink) {
                runAttributes[.link] = destination
            }
            for origin in run.origins {
                text.addAttributes(runAttributes, range: map.range(forSource: origin.source))
            }
        }
        if checkbox != .checked {
            self.styleMentions(of: block, in: text, map: map)
        }
        self.hideMarkers(of: block, in: text, map: map, font: attributes[.font])
        let firstLine = string.paragraphRange(for: NSRange(location: lines.location, length: 0))
        if case .heading(let level, let keyword?, _) = block.kind {
            // The keyword follows the stars and one space.
            let style = NotesTheme.keywordStyle(keyword, in: self.theme, heading: block.textStyle)
            var keywordAttributes: [NSAttributedString.Key: Any] = [
                .font: self.typography.font(style), .foregroundColor: keyword == "DONE" ? NSColor.secondaryLabelColor : NSColor.controlAccentColor
            ]
            keywordAttributes[.kern] = style.tracking == 0 ? nil : style.tracking
            text.addAttributes(keywordAttributes, range: NSIntersectionRange(NSRange(location: firstLine.location + level + 1, length: keyword.utf16.count), firstLine))
        }
        if checkbox != nil, let match = string.substring(with: firstLine).firstMatch(of: /^\s*(?:[-+*]|\d+[.)])\s+(\[[ xX-]\])/) {
            let start = string.substring(with: firstLine)[..<match.1.startIndex].utf16.count
            text.addAttributes([.link: Self.checkboxLink, .foregroundColor: NSColor.controlAccentColor], range: NSRange(location: firstLine.location + start, length: 3))
        }
    }

    /// Colors the block's mentions. Its runs are read as one text, with a placeholder for code, links, and everything else that
    /// can't hold mentions, as the index reads it.
    private func styleMentions(of block: PresentationBlock, in text: NSMutableAttributedString, map: SourceMap) {
        var shown = ""
        var origins: [TextOrigin] = []
        for run in block.runs {
            let start = shown.utf8.count
            if run.decorations.isEmpty == true {
                shown += run.text
                origins += run.origins.filter(\.mapsEveryOffset).map { TextOrigin(text: $0.text.lowerBound + start ..< $0.text.upperBound + start, source: $0.source) }
            }
            else {
                shown += Mention.placeholder
            }
        }
        for mention in Mention.all(in: shown) {
            let start = shown.utf8.distance(from: shown.startIndex, to: mention.range.lowerBound)
            let range = start ..< start + shown[mention.range].utf8.count
            for origin in origins where origin.text.overlaps(range) == true {
                let part = range.clamped(to: origin.text)
                let shift = origin.source.lowerBound - origin.text.lowerBound
                text.addAttribute(.foregroundColor, value: NSColor.controlAccentColor, range: map.range(forSource: part.lowerBound + shift ..< part.upperBound + shift))
            }
        }
    }

    /// Hides the emphasis markers around the block's runs: the marker characters right before and after a run's text that
    /// no run covers, going outward, so nested markers such as `/*` hide too. Heading stars and list bullets are followed by
    /// a space, so they never touch a run and stay.
    private func hideMarkers(of block: PresentationBlock, in text: NSMutableAttributedString, map: SourceMap, font: Any?) {
        let string = text.mutableString
        let covered = NSMutableIndexSet()
        let ranges = block.runs.flatMap(\.origins).map { map.range(forSource: $0.source) }.filter { $0.length > 0 }
        for range in ranges {
            covered.add(in: range)
        }
        let hidden: [NSAttributedString.Key: Any] = [.font: Self.hiddenFont, .foregroundColor: NSColor.clear, Self.hiddenMarkerAttribute: font as Any]
        for range in ranges {
            var before = range.location - 1
            while before >= 0, covered.contains(before) == false, Self.markerCharacters.contains(string.character(at: before)) == true {
                text.addAttributes(hidden, range: NSRange(location: before, length: 1))
                before -= 1
            }
            var after = range.upperBound
            while after < string.length, covered.contains(after) == false, Self.markerCharacters.contains(string.character(at: after)) == true {
                text.addAttributes(hidden, range: NSRange(location: after, length: 1))
                after += 1
            }
        }
    }

    /// The destination of a clicked link, which AppKit hands over as text or as a URL.
    internal static func destination(of link: Any) -> String {
        return (link as? String) ?? (link as? URL)?.absoluteString ?? ""
    }

    /// Shows the hidden emphasis markers of the paragraphs the selection touches, and hides those of `revealed`, which it
    /// touched before, so the caret never steps over characters it can't see. Returns the paragraphs whose markers show now.
    internal static func revealMarkers(in text: NSMutableAttributedString, selection: NSRange, revealed: NSRange?) -> NSRange {
        let whole = NSRange(location: 0, length: text.length)
        // Not `NSIntersectionRange`: for a caret at the end of the text it gives the start of the text.
        let start = min(selection.location, whole.length)
        let paragraph = text.mutableString.paragraphRange(for: NSRange(location: start, length: min(selection.length, whole.length - start)))
        if paragraph != revealed {
            if let revealed = revealed {
                Self.setMarkersVisible(false, in: text, range: NSIntersectionRange(revealed, whole))
            }
            Self.setMarkersVisible(true, in: text, range: paragraph)
        }
        return paragraph
    }

    /// Shows the hidden markers in `range` dimmed in the font they hide in, or hides them again.
    internal static func setMarkersVisible(_ isVisible: Bool, in text: NSMutableAttributedString, range: NSRange) {
        text.enumerateAttribute(Self.hiddenMarkerAttribute, in: range) { value, markerRange, _ in
            if let font = value as? NSFont {
                text.addAttributes(
                    [.font: isVisible == true ? font : Self.hiddenFont, .foregroundColor: isVisible == true ? NSColor.secondaryLabelColor : NSColor.clear],
                    range: markerRange)
            }
        }
    }

    /// The block's paragraph style on each of its lines: the space before on the first, the space after on the last. Lines
    /// show their own indentation, so there is no indent.
    private func styleParagraphs(of block: PresentationBlock, in lines: NSRange, text: NSMutableAttributedString) {
        var location = lines.location
        while location < lines.upperBound {
            let line = text.mutableString.paragraphRange(for: NSRange(location: location, length: 0))
            let style = NotesTypography.paragraphStyle(block.blockStyle, text: block.textStyle)
            style.headIndent = 0
            style.firstLineHeadIndent = 0
            style.paragraphSpacingBefore = line.location == lines.location ? style.paragraphSpacingBefore : 0
            style.paragraphSpacing = line.upperBound >= lines.upperBound ? style.paragraphSpacing : 0
            text.addAttribute(.paragraphStyle, value: style, range: line)
            location = line.upperBound
        }
    }

    /// The checkbox of a list item block, or nil.
    private static func checkbox(of block: PresentationBlock) -> CheckboxState? {
        for case .listItem(_, _, _, let checkbox) in block.containers.reversed() {
            return checkbox
        }
        return nil
    }

    private static func isLink(_ decoration: RunDecoration) -> Bool {
        if case .link = decoration {
            return true
        }
        return false
    }
}
