import AppKit
import IntertextCore
import IntertextPresentation
import IntertextStyle
import IntertextText

/// Styles the editor's text, the note's source from its body on, with the presentation Intertext built from that source.
///
/// Each block's lines get the block's font and paragraph style, and the text of its runs their own style. Markup is hidden:
/// inline emphasis markers (`/`, `*`, `_`, `+`, `=`, `~` right around the text they mark), a heading's stars, and a link's brackets
/// and target, or just the brackets when the link has no description. `hiddenMarkerAttribute` marks it, so `MarkupTextView` can
/// lead the caret around it. Bullets and checkboxes keep their characters, and `listMarkerAttribute` says what to show for them.
/// Everything else around the runs, such as tags and counters, stays visible in the block's font, dimmed. Text no block covers,
/// such as blank lines and comments, is dimmed body text. `TODO` keywords get the accent color, `DONE` is dimmed, and checkboxes
/// are links the editor handles.
@MainActor
internal struct NoteStyler {
    /// The link of a checkbox: the text view reports a click on it to its delegate, without a mouse handler of the app's own.
    internal static let checkboxLink = "internote-checkbox:"
    /// The attributes the styler owns; it removes them before styling, so others, such as marked text's underline, stay.
    internal static let keys: [NSAttributedString.Key] = [
        .font, .foregroundColor, .paragraphStyle, .kern, .ligature, .link, .toolTip, .obliqueness, .underlineStyle, .strikethroughStyle,
        NotesTypography.languageAttribute, NoteStyler.hiddenMarkerAttribute, NoteStyler.listMarkerAttribute, NoteStyler.headingSpaceAttribute,
        NoteStyler.tableAttribute, NoteStyler.tableRowAttribute
    ]
    /// Marks hidden markup; its value is a `HiddenMarkup`.
    internal static let hiddenMarkerAttribute = NSAttributedString.Key("internote.hiddenMarker")
    /// Marks the character a drawn bullet or checkbox stands in for; its value is a `ListMarker`.
    internal static let listMarkerAttribute = NSAttributedString.Key("internote.listMarker")
    /// Marks the line of a heading; its value is a `HeadingSpace`.
    internal static let headingSpaceAttribute = NSAttributedString.Key("internote.headingSpace")
    /// The characters that mark inline emphasis, code, and verbatim text in org.
    internal static let markerCharacters: Set<unichar> = Set("/*_+=~".utf16)
    /// A font too small to see, for hidden markers.
    internal static let hiddenFont = NSFont.systemFont(ofSize: 0.01)

    internal let typography: NotesTypography
    internal let theme: Theme
    internal let bullets: BulletStyle
    internal let checkboxes: CheckboxStyle
    internal let checkboxSize: CheckboxSize
    /// The heights and the space of lines the theme has no rules for.
    internal let lines: CustomLineSpacing
    /// How far each level of a list moves in, as a fraction of the text size.
    private static let levelIndent = 1.6
    private let indents = ListIndents()
    /// The height of a blank line.
    private let lineHeight: CGFloat
    /// The width of the column of text; nil for the full width.
    internal let columnWidth: CGFloat?
    /// The note's `#+LANGUAGE:`, for hyphenation.
    internal var language: String?

    internal init(settings: TypographySettings, language: String? = nil) {
        let typography = NotesTypography(contrast: settings.contrast)
        self.typography = typography
        self.theme = NotesTheme.make(from: settings)
        self.bullets = settings.bullets
        self.checkboxes = settings.checkboxes
        self.checkboxSize = settings.checkboxSize
        self.lines = settings.lines
        let font = typography.font(TextStyle(fontFamily: settings.fontFamily, fontSize: settings.pointSize, fontWeight: settings.customFont?.weight ?? .regular))
        let least = max((font.ascender - font.descender + font.leading) * settings.lines.multiple, settings.lines.minimum * settings.pointSize)
        let most = settings.lines.maximum == 0 ? least : max(settings.lines.maximum, settings.lines.minimum) * settings.pointSize
        self.lineHeight = min(least, most) + settings.lines.between * settings.pointSize
        self.columnWidth = settings.charactersPerLine.map {
            LineLength.width(characters: $0, font: font, characterSpacing: settings.characterSpacingFraction * settings.pointSize)
        }
        self.language = language
    }

    /// The attributes of text no block covers.
    internal var baseAttributes: [NSAttributedString.Key: Any] {
        let style = self.theme.rules.filter { $0.selector == .document }.reduce(TextStyle.builtInDefault) { $1.textStyle.applied(to: $0) }
        var attributes = self.typography.attributes(text: style, block: BlockStyle(), language: self.language)
        attributes[.foregroundColor] = NSColor.secondaryLabelColor
        attributes[.paragraphStyle] = self.paragraphStyle(BlockStyle(), text: style)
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
        self.style(text, in: NSRange(location: 0, length: text.length), bodyStart: 0, snapshot: self.snapshot(of: text.string))
    }

    /// The presentation of a text that is no note of the library yet.
    internal func snapshot(of text: String) -> PresentationSnapshot {
        let identity = SourceIdentity(uri: URL(filePath: "/draft.org"), format: .org, language: nil)
        return DocumentAnalyzer(theme: self.theme).analyze(SourceDocument(identity: identity, text: TextSnapshot(text)))
    }

    /// Styles the paragraphs `range` touches in `text`, which shows the snapshot's source from `bodyStart` on. `blocks` are
    /// the indices of the blocks that may lie there; every block when nil.
    internal func style(_ text: NSMutableAttributedString, in range: NSRange, bodyStart: Int, snapshot: PresentationSnapshot, blocks: Range<Int>? = nil) {
        let string = text.mutableString
        let touched = string.paragraphRange(for: range)
        let region = Self.wholeTables(around: touched, in: string)
        // More lines than the caller knows of have more blocks.
        let blocks = region == touched ? blocks : nil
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
        self.spaceHeadings(around: region, in: text)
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
        if case .table(let rows) = block.kind {
            var depth = 0
            for case .listItem in block.containers {
                depth += 1
            }
            let indent = depth == 0 ? nil : self.indentOfItem(above: lines, in: text, depth: depth, size: block.textStyle.fontSize)
            self.draw(block, rows: rows, lines: lines, indent: indent, in: text, map: map)
            return
        }
        let checkbox = Self.checkbox(of: block)
        for run in block.runs {
            var runAttributes = self.typography.attributes(for: run, in: block, language: self.language)
            runAttributes[.paragraphStyle] = nil
            if checkbox == .checked {
                runAttributes[.foregroundColor] = NSColor.secondaryLabelColor
            }
            // A link shows only its description, so a tooltip says where it goes.
            if case .link(let destination, _)? = run.decorations.first(where: Self.isLink) {
                runAttributes[.link] = destination
                runAttributes[.toolTip] = destination
            }
            for origin in run.origins {
                text.addAttributes(runAttributes, range: map.range(forSource: origin.source))
            }
        }
        self.hideMarkup(of: block, lines: lines, in: text, map: map)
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
        var depth = 0
        var isFirstBlock = false
        for case .listItem(_, _, let isFirst, _) in block.containers {
            depth += 1
            isFirstBlock = isFirst
        }
        if depth > 0 {
            self.styleListMarkers(depth: depth, checkbox: checkbox, in: firstLine, text: text)
        }
        if depth > 0, block.kind == .paragraph {
            self.indentItem(depth: depth, isFirstBlock: isFirstBlock, in: lines, text: text, size: block.textStyle.fontSize)
        }
    }

    /// Draws the bullet and the checkbox of a list item's first line in the chosen style. A drawn checkbox stands alone, without the bullet
    /// before it; a number stays. The checkbox is a link in every style.
    private func styleListMarkers(depth: Int, checkbox: CheckboxState?, in line: NSRange, text: NSMutableAttributedString) {
        guard let match = text.mutableString.substring(with: line).firstMatch(of: /^([ \t]*)([-+*]|\d+[.)])([ \t]+)(\[[ xX-]\])?/) else {
            return
        }
        let bullet = line.location + match.1.utf16.count
        if match.2.count == 1, let character = self.bullets.character(depth: depth) {
            text.addAttribute(Self.listMarkerAttribute, value: ListMarker.bullet(character), range: NSRange(location: bullet, length: 1))
        }
        guard let checkbox = checkbox, match.4 != nil else {
            return
        }
        let box = NSRange(location: bullet + match.2.utf16.count + match.3.utf16.count, length: 3)
        if let shape = self.checkboxes.symbolName {
            if match.2.count == 1 {
                let marker = NSRange(location: bullet, length: box.location - bullet)
                text.removeAttribute(Self.listMarkerAttribute, range: marker)
                self.hide(HiddenMarkup(kind: .bullet), marker, in: text)
            }
            text.addAttribute(
                Self.listMarkerAttribute, value: ListMarker.checkbox(shape: shape, mark: ListMarker.mark(checkbox), scale: self.checkboxSize.scale),
                range: NSRange(location: box.location, length: 1))
            self.hide(HiddenMarkup(kind: .checkbox), NSRange(location: box.location + 1, length: 2), in: text)
            text.addAttribute(.link, value: Self.checkboxLink, range: box)
        }
        else {
            text.addAttributes([.link: Self.checkboxLink, .foregroundColor: NSColor.controlAccentColor], range: box)
        }
    }

    /// Lines up the lines of a paragraph in a list item with the item's text, wrapped ones and those the source breaks, and moves each level
    /// in by the same step. The source keeps its spaces, and each is drawn as wide as that needs.
    private func indentItem(depth: Int, isFirstBlock: Bool, in lines: NSRange, text: NSMutableAttributedString, size: Double) {
        let string = text.mutableString
        var indent: CGFloat?
        // By location: after the last line of a text without a final newline comes the same line again.
        var location = lines.location
        while location < lines.upperBound {
            let line = string.paragraphRange(for: NSRange(location: location, length: 0))
            if location == lines.location, isFirstBlock == true, let start = Self.itemStart(of: line, in: string) {
                self.fixSpaces(in: start.marker, of: text)
                let level = self.levelIndent(start.spaces, in: text, depth: depth, size: size)
                let gap = self.width(ofSpaces: start.gap, in: text)
                let width = level + self.indents.width(ofMarker: start.marker, in: text, depth: depth) + gap
                self.lineUp(line, indent: width, spaces: [(start.spaces, level), (start.gap, gap)], in: text)
                indent = width
            }
            else {
                indent = indent ?? self.indentOfItem(above: line, in: text, depth: depth, size: size)
                if let width = indent {
                    self.lineUp(line, indent: width, spaces: [(Self.spaces(at: line, in: string), width)], in: text)
                }
            }
            location = line.upperBound
        }
    }

    /// The indent of the item a later paragraph of it belongs to: the nearest item above that starts further left.
    private func indentOfItem(above line: NSRange, in text: NSMutableAttributedString, depth: Int, size: Double) -> CGFloat? {
        let string = text.mutableString
        let spaces = Self.spaces(at: line, in: string).length
        var item: ItemStart?
        var location = line.location
        while item == nil, location > 0 {
            let above = string.paragraphRange(for: NSRange(location: location - 1, length: 0))
            item = Self.itemStart(of: above, in: string).flatMap { $0.spaces.length < spaces ? $0 : nil }
            location = above.location
        }
        return item.map { item in
            return self.levelIndent(item.spaces, in: text, depth: depth, size: size) + self.indents.width(ofMarker: item.marker, in: text, depth: depth)
                + self.width(ofSpaces: item.gap, in: text)
        }
    }

    /// Where a list of this depth starts: a step for each level, or more when the source's spaces need it.
    private func levelIndent(_ spaces: NSRange, in text: NSMutableAttributedString, depth: Int, size: Double) -> CGFloat {
        return max(CGFloat(Self.levelIndent * size) * CGFloat(depth - 1), self.width(ofSpaces: spaces, in: text))
    }

    private func width(ofSpaces spaces: NSRange, in text: NSMutableAttributedString) -> CGFloat {
        guard spaces.length > 0, let font = text.attribute(.font, at: spaces.location, effectiveRange: nil) as? NSFont else {
            return 0
        }
        return self.indents.width(ofSpaceIn: font) * CGFloat(spaces.length)
    }

    /// Indents a line's wrapped lines, and draws spaces with a width of their own together.
    private func lineUp(_ line: NSRange, indent: CGFloat, spaces: [(range: NSRange, width: CGFloat)], in text: NSMutableAttributedString) {
        let style = NSMutableParagraphStyle()
        if let current = text.attribute(.paragraphStyle, at: line.location, effectiveRange: nil) as? NSParagraphStyle {
            style.setParagraphStyle(current)
        }
        style.headIndent = indent
        text.addAttribute(.paragraphStyle, value: style, range: line)
        for (range, width) in spaces where range.length > 0 {
            text.addAttributes([Self.listMarkerAttribute: ListMarker.space(width: width / CGFloat(range.length)), .kern: 0], range: range)
        }
    }

    /// Keeps the spaces that show in a marker, such as in `1. [ ]`, from being stretched in justified text.
    private func fixSpaces(in marker: NSRange, of text: NSMutableAttributedString) {
        for location in marker.location ..< marker.upperBound where [0x20, 0x09].contains(text.mutableString.character(at: location)) == true {
            let space = NSRange(location: location, length: 1)
            if text.attribute(Self.hiddenMarkerAttribute, at: location, effectiveRange: nil) == nil {
                text.addAttributes([Self.listMarkerAttribute: ListMarker.space(width: self.width(ofSpaces: space, in: text)), .kern: 0], range: space)
            }
        }
    }

    /// The parts of an item's first line before its text.
    private struct ItemStart {
        /// The spaces before the marker.
        let spaces: NSRange
        /// The bullet or number, with the checkbox.
        let marker: NSRange
        /// The spaces after it.
        let gap: NSRange
    }

    private static func itemStart(of line: NSRange, in string: NSString) -> ItemStart? {
        guard let match = string.substring(with: line).prefixMatch(of: /([ \t]*)((?:[-+*]|\d+[.)])(?:[ \t]+\[[ xX-]\])?)([ \t]+|$)/) else {
            return nil
        }
        let spaces = NSRange(location: line.location, length: match.1.utf16.count)
        let marker = NSRange(location: spaces.upperBound, length: match.2.utf16.count)
        return ItemStart(spaces: spaces, marker: marker, gap: NSRange(location: marker.upperBound, length: match.3.utf16.count))
    }

    /// The white space a line starts with.
    private static func spaces(at line: NSRange, in string: NSString) -> NSRange {
        var end = line.location
        while end < line.upperBound, [0x20, 0x09].contains(string.character(at: end)) == true {
            end += 1
        }
        return NSRange(location: line.location, length: end - line.location)
    }

    // MARK: - Hidden markup

    /// Hides the block's markup: a heading's stars, the brackets and targets of links, and the emphasis markers around the runs.
    private func hideMarkup(of block: PresentationBlock, lines: NSRange, in text: NSMutableAttributedString, map: SourceMap) {
        let string = text.mutableString
        let covered = NSMutableIndexSet()
        var marked = block.runs.flatMap(\.origins).map { map.range(forSource: $0.source) }.filter { $0.length > 0 }
        for range in marked {
            covered.add(in: range)
        }
        let brackets = NSMutableIndexSet()
        switch block.kind {
            case .heading(let level, _, _):
                self.hideStars(level, at: string.paragraphRange(for: NSRange(location: lines.location, length: 0)), in: text)
                marked += self.hideLinks(in: lines, of: text, covered: covered, brackets: brackets)
            case .paragraph:
                marked += self.hideLinks(in: lines, of: text, covered: covered, brackets: brackets)
            default:
                break
        }
        // The marker characters right before and after marked text that no run covers, going outward, so nested markers such as `/*` hide too.
        // Heading stars and list bullets are followed by a space, so they never touch a run.
        let markers = NSMutableIndexSet()
        func isMarker(_ location: Int) -> Bool {
            return covered.contains(location) == false && Self.markerCharacters.contains(string.character(at: location)) == true
        }
        for range in marked {
            var before = range.location - 1
            while before >= 0, brackets.contains(before) == true || isMarker(before) == true {
                markers.add(before)
                before -= 1
            }
            var after = range.upperBound
            while after < string.length, brackets.contains(after) == true || isMarker(after) == true {
                markers.add(after)
                after += 1
            }
        }
        markers.remove(brackets as IndexSet)
        self.hidePairs(markers as IndexSet, in: text)
    }

    /// Hides emphasis markers. The same character closes what it opened last, since org doesn't nest a marker in itself.
    private func hidePairs(_ markers: IndexSet, in text: NSMutableAttributedString) {
        var open: [(character: unichar, markup: HiddenMarkup)] = []
        for location in markers {
            let character = text.mutableString.character(at: location)
            let index = open.lastIndex { $0.character == character }
            let markup = HiddenMarkup(kind: .emphasis, opening: index.map { open[$0].markup })
            if let index = index {
                open.removeSubrange(index...)
            }
            else {
                open.append((character, markup))
            }
            self.hide(markup, NSRange(location: location, length: 1), in: text)
        }
    }

    /// Hides a heading's stars and the space after them. A heading without text keeps them, or its line would look empty.
    private func hideStars(_ level: Int, at line: NSRange, in text: NSMutableAttributedString) {
        let title = text.mutableString.substring(with: line).dropFirst(level)
        let spaces = title.prefix { $0 == " " }.count
        if title.contains(where: { $0.isWhitespace == false }) == true {
            self.hide(HiddenMarkup(kind: .heading), NSRange(location: line.location, length: level + spaces), in: text)
        }
    }

    /// Hides the brackets of the links in `lines`, with the target when there is a description, and adds them to `brackets`. A link
    /// without one shows its target, which has no run, so its range is returned. An opening bracket in a run, such as in code, is text.
    private func hideLinks(
        in lines: NSRange, of text: NSMutableAttributedString, covered: NSMutableIndexSet, brackets: NSMutableIndexSet
    ) -> [NSRange] {
        var targets: [NSRange] = []
        let source = text.mutableString.substring(with: lines)
        for match in source.matches(of: /\[\[([^\[\]]+)\](?:\[([^\[\]]+)\])?\]/) {
            let range = NSRange(match.range, in: source)
            let start = lines.location + range.location
            guard covered.contains(start) == false else {
                continue
            }
            let target = NSRange(match.1.startIndex ..< match.1.endIndex, in: source)
            var shown = NSRange(location: lines.location + target.location, length: target.length)
            if let description = match.2 {
                let label = NSRange(description.startIndex ..< description.endIndex, in: source)
                shown = NSRange(location: lines.location + label.location, length: label.length)
            }
            else {
                let destination = String(match.1)
                text.addAttributes([.link: destination, .toolTip: destination, .foregroundColor: NSColor.controlAccentColor], range: shown)
                covered.add(in: shown)
                targets.append(shown)
            }
            let opening = HiddenMarkup(kind: .link)
            let before = NSRange(location: start, length: shown.location - start)
            let after = NSRange(location: shown.upperBound, length: lines.location + range.upperBound - shown.upperBound)
            self.hide(opening, before, in: text)
            self.hide(HiddenMarkup(kind: .link, opening: opening), after, in: text)
            brackets.add(in: before)
            brackets.add(in: after)
        }
        return targets
    }

    private func hide(_ markup: HiddenMarkup, _ range: NSRange, in text: NSMutableAttributedString) {
        // Without the character spacing, which would add up to a gap.
        text.addAttributes([.font: Self.hiddenFont, .foregroundColor: NSColor.clear, .kern: 0, Self.hiddenMarkerAttribute: markup], range: range)
    }

    /// The destination of a clicked link, which AppKit hands over as text or as a URL.
    internal static func destination(of link: Any) -> String {
        return (link as? String) ?? (link as? URL)?.absoluteString ?? ""
    }

    /// The paragraph style of a text, whose line heights are in proportion to its size, so larger headings have room.
    private func paragraphStyle(_ block: BlockStyle, text: TextStyle) -> NSMutableParagraphStyle {
        let style = NotesTypography.paragraphStyle(block, text: text)
        style.minimumLineHeight = self.lines.minimum * text.fontSize
        // A greatest height below the least one would cut the text.
        style.maximumLineHeight = self.lines.maximum == 0 ? 0 : max(self.lines.maximum, self.lines.minimum) * text.fontSize
        style.lineSpacing = self.lines.between * text.fontSize
        return style
    }

    /// The block's paragraph style on each of its lines: the space before on the first, the space after on the last. Lines
    /// show their own indentation, so there is no indent but that of list items, which comes later.
    private func styleParagraphs(of block: PresentationBlock, in lines: NSRange, text: NSMutableAttributedString) {
        var location = lines.location
        while location < lines.upperBound {
            let line = text.mutableString.paragraphRange(for: NSRange(location: location, length: 0))
            let style = self.paragraphStyle(block.blockStyle, text: block.textStyle)
            style.headIndent = 0
            style.firstLineHeadIndent = 0
            style.paragraphSpacingBefore = line.location == lines.location ? style.paragraphSpacingBefore : 0
            style.paragraphSpacing = line.upperBound >= lines.upperBound ? style.paragraphSpacing : 0
            text.addAttribute(.paragraphStyle, value: style, range: line)
            location = line.upperBound
        }
        if case .heading = block.kind {
            let space = HeadingSpace(above: CGFloat(block.blockStyle.marginBefore), below: CGFloat(block.blockStyle.marginAfter))
            text.addAttribute(Self.headingSpaceAttribute, value: space, range: lines)
        }
    }

    /// Gives the headings in a region and right beside it their space, which depends on the blank lines around them: those may have changed
    /// while the heading didn't.
    private func spaceHeadings(around region: NSRange, in text: NSMutableAttributedString) {
        let string = text.mutableString
        let start = Self.lines(before: region.location, in: string).text?.location ?? 0
        let end = Self.lines(after: region.upperBound, in: string).text?.upperBound ?? string.length
        text.enumerateAttribute(Self.headingSpaceAttribute, in: NSRange(location: start, length: end - start)) { value, range, _ in
            guard let space = value as? HeadingSpace else {
                return
            }
            // Headings of the same level right below each other are one range.
            var location = range.location
            while location < range.upperBound {
                let line = string.paragraphRange(for: NSRange(location: location, length: 0))
                self.space(line, space, in: text)
                location = line.upperBound
            }
        }
    }

    private func space(_ heading: NSRange, _ space: HeadingSpace, in text: NSMutableAttributedString) {
        let string = text.mutableString
        let above = Self.lines(before: heading.location, in: string)
        let isBlankLineBelow = Self.lines(after: heading.upperBound, in: string).blank > 0
        let style = NSMutableParagraphStyle()
        if let current = text.attribute(.paragraphStyle, at: heading.location, effectiveRange: nil) as? NSParagraphStyle {
            style.setParagraphStyle(current)
        }
        style.paragraphSpacing = space.below(isBlankLineBelow: isBlankLineBelow)
        // Nothing above the first line of a note.
        style.paragraphSpacingBefore = 0
        if let before = above.text, let paragraph = text.attribute(.paragraphStyle, at: before.location, effectiveRange: nil) as? NSParagraphStyle {
            style.paragraphSpacingBefore = space.above(
                blankLines: above.blank, lineHeight: self.lineHeight, spaceBefore: paragraph.paragraphSpacing, isBlankLineBelow: isBlankLineBelow,
                isAfterHeading: text.attribute(Self.headingSpaceAttribute, at: before.location, effectiveRange: nil) != nil)
        }
        text.addAttribute(.paragraphStyle, value: style, range: heading)
    }

    /// The blank lines right before a line's start, and the line with text before them. Drawers below headings don't count, since a note hides them.
    private static func lines(before location: Int, in string: NSString) -> (blank: Int, text: NSRange?) {
        var blank = 0
        var location = location
        while location > 0 {
            let line = string.paragraphRange(for: NSRange(location: location - 1, length: 0))
            guard Self.isBlank(line, in: string) == true else {
                guard let drawer = HeadingDrawers.drawer(endingAt: location, in: string) else {
                    return (blank, line)
                }
                location = drawer.hidden.location
                continue
            }
            blank += 1
            location = line.location
        }
        return (blank, nil)
    }

    /// The blank lines right after a line's end, and the line with text after them.
    private static func lines(after location: Int, in string: NSString) -> (blank: Int, text: NSRange?) {
        var blank = 0
        var location = location
        while location < string.length {
            let line = string.paragraphRange(for: NSRange(location: location, length: 0))
            guard Self.isBlank(line, in: string) == true else {
                guard let drawer = HeadingDrawers.drawer(startingAt: location, in: string) else {
                    return (blank, line)
                }
                location = drawer.hidden.upperBound
                continue
            }
            blank += 1
            location = line.upperBound
        }
        return (blank, nil)
    }

    private static func isBlank(_ line: NSRange, in string: NSString) -> Bool {
        return string.rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted, options: [], range: line).location == NSNotFound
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
