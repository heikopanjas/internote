import AppKit
import IntertextStyle
import Testing

@testable import Internote

@MainActor
struct NoteStylerTests {
    let styler = NoteStyler(settings: .standard)

    func attribute(_ key: NSAttributedString.Key, of marker: String, in text: NSAttributedString, offset: Int = 0) throws -> Any? {
        let range = (text.string as NSString).range(of: marker)
        try #require(range.location != NSNotFound)
        return text.attribute(key, at: range.location + offset, effectiveRange: nil)
    }

    func color(of marker: String, in text: NSAttributedString, offset: Int = 0) throws -> NSColor? {
        return try self.attribute(.foregroundColor, of: marker, in: text, offset: offset) as? NSColor
    }

    func font(of marker: String, in text: NSAttributedString) throws -> NSFont? {
        return try self.attribute(.font, of: marker, in: text) as? NSFont
    }

    @Test func markupIsHiddenAndTheRestIsDimmed() throws {
        let text = self.styler.styled("* Liste :einkauf:\nEin *fetter* Satz mit [[https://example.com][Link]].\n\n# Kommentar\n")
        #expect(text.string.hasPrefix("* Liste") == true)
        #expect(try self.color(of: "* Liste", in: text) == .clear)
        #expect(try self.color(of: "Liste", in: text) == .labelColor)
        #expect(try self.color(of: ":einkauf:", in: text) == .secondaryLabelColor)
        #expect(try self.font(of: "Liste", in: text)?.pointSize == 20)
        #expect(try self.font(of: "* Liste", in: text) == NoteStyler.hiddenFont)
        #expect(try self.attribute(NoteStyler.hiddenMarkerAttribute, of: "*fetter*", in: text) != nil)
        #expect(try self.color(of: "fetter*", in: text) == .labelColor)
        #expect(try self.attribute(.link, of: "Link]]", in: text) as? String == "https://example.com")
        #expect(try self.color(of: "Link]]", in: text) == .controlAccentColor)
        #expect(try self.attribute(.toolTip, of: "Link]]", in: text) as? String == "https://example.com")
        #expect(try self.color(of: "[[https", in: text) == .clear)
        #expect(try self.attribute(.kern, of: "[[https", in: text) as? Int == 0)
        #expect(try self.color(of: "# Kommentar", in: text) == .secondaryLabelColor)
    }

    @Test func linesOfABlockShareItsSpacing() throws {
        let text = self.styler.styled("* Titel\nEine Zeile\nund noch eine\n")
        let first = try #require(try self.attribute(.paragraphStyle, of: "Eine Zeile", in: text) as? NSParagraphStyle)
        let second = try #require(try self.attribute(.paragraphStyle, of: "und noch", in: text) as? NSParagraphStyle)
        #expect(first.paragraphSpacing == 0)
        #expect(second.paragraphSpacing == 6)
        #expect(second.paragraphSpacingBefore == 0)
        let heading = try #require(try self.attribute(.paragraphStyle, of: "* Titel", in: text) as? NSParagraphStyle)
        // Nothing is above it.
        #expect(heading.paragraphSpacingBefore == 0)
    }

    @Test func lineHeightsGrowWithTheText() throws {
        var settings = TypographySettings()
        settings.customLineSpacing = CustomLineSpacing(multiple: 1, minimum: 1.2, maximum: 2, between: 0.2)
        let text = NoteStyler(settings: settings).styled("* Titel\nText\n\n")
        let title = try #require(try self.attribute(.paragraphStyle, of: "Titel", in: text) as? NSParagraphStyle)
        #expect([title.minimumLineHeight, title.maximumLineHeight, title.lineSpacing] == [24, 40, 4])
        // A greatest height below the least one doesn't cut the text.
        settings.customLineSpacing = CustomLineSpacing(multiple: 1, minimum: 2, maximum: 1)
        let limited = NoteStyler(settings: settings).styled("Text\n")
        #expect((try self.attribute(.paragraphStyle, of: "Text", in: limited) as? NSParagraphStyle)?.maximumLineHeight == 30)
        // Blank lines have the text's.
        let blank = try #require(text.attribute(.paragraphStyle, at: text.length - 1, effectiveRange: nil) as? NSParagraphStyle)
        #expect([blank.minimumLineHeight, blank.maximumLineHeight, blank.lineSpacing] == [18, 30, 3])
    }

    @Test func keywordsAndCheckboxesStandOut() throws {
        let text = self.styler.styled("* TODO Kaufen\n** DONE Erledigt\n- [ ] Milch\n- [X] Brot\n  + [-] Teil\n")
        #expect(try self.color(of: "TODO", in: text) == .controlAccentColor)
        #expect(try self.color(of: "DONE", in: text) == .secondaryLabelColor)
        #expect(try self.font(of: "TODO", in: text)?.pointSize == 11)
        #expect(try self.attribute(.link, of: "[ ]", in: text) as? String == NoteStyler.checkboxLink)
        #expect(try self.attribute(.link, of: "[-]", in: text) as? String == NoteStyler.checkboxLink)
        #expect(try self.marker(of: "[ ]", in: text) == .checkbox(shape: "square", mark: nil, scale: 1))
        #expect(try self.marker(of: "[X]", in: text) == .checkbox(shape: "square", mark: "checkmark", scale: 1))
        #expect(try self.marker(of: "[-]", in: text) == .checkbox(shape: "square", mark: "minus", scale: 1))
        // A drawn checkbox stands alone.
        #expect(try self.marker(of: "- [ ]", in: text) == nil)
        #expect(try self.color(of: "- [ ]", in: text) == .clear)
        #expect(try self.color(of: "+ [-]", in: text) == .clear)
        #expect(try self.color(of: "Milch", in: text) == .labelColor)
        #expect(try self.color(of: "Brot", in: text) == .secondaryLabelColor)
        #expect(try self.attribute(.link, of: "- [ ]", in: text) == nil)
    }

    func marker(of marker: String, in text: NSAttributedString) throws -> ListMarker? {
        return try self.attribute(NoteStyler.listMarkerAttribute, of: marker, in: text) as? ListMarker
    }

    /// What shows of a source.
    func visible(_ source: String, _ styler: NoteStyler? = nil) -> String {
        let text = (styler ?? self.styler).styled(source)
        let hidden = NSMutableString(string: source)
        text.enumerateAttribute(NoteStyler.hiddenMarkerAttribute, in: NSRange(location: 0, length: text.length), options: .reverse) { value, range, _ in
            if value != nil {
                hidden.deleteCharacters(in: range)
            }
        }
        return hidden as String
    }

    @Test(arguments: [
        ("*** Kopf\n", "Kopf\n"), ("*  Kopf\n", "Kopf\n"), ("* \n", "* \n"), ("*\n", "*\n"), ("* TODO Kopf\n", "TODO Kopf\n"), ("**fett\n", "**fett\n"),
        ("[[id:a][Eins]] und [[id:b][/Zwei/]]\n", "Eins und Zwei\n"), ("[[id:a]]\n", "id:a\n"), ("/[[id:a][Link]]/ *[[id:b]]*\n", "Link id:b\n"),
        ("~[[id:a][b]]~\n", "[[id:a][b]]\n"), ("#+begin_src c\na[[1][2]]\n#+end_src\n", "#+begin_src c\na[[1][2]]\n#+end_src\n"), ("[[id:a][]]\n", "[[id:a][]]\n"),
        ("/a *b* c/ und a/b/c\n", "a b c und a/b/c\n"), ("- [[id:a][Link]] :: x\n", "- Link :: x\n"), ("* [[id:a][Link]]\n", "Link\n")
    ])
    func onlyMarkupIsHidden(source: String, expected: String) {
        #expect(self.visible(source) == expected)
    }

    @Test func linksWithoutADescriptionShowTheirTarget() throws {
        let text = self.styler.styled("Siehe [[https://example.com]].\n")
        #expect(try self.attribute(.link, of: "https", in: text) as? String == "https://example.com")
        #expect(try self.color(of: "https", in: text) == .controlAccentColor)
    }

    @Test func listMarkersFollowTheSettings() throws {
        let source = "- Eins\n  - Zwei\n    - Drei\n    - [X] Vier\n1. [ ] Fünf\n"
        let byLevel = NoteStyler(settings: TypographySettings(bullets: .byLevel, checkboxes: .circle, checkboxSize: .large)).styled(source)
        #expect(try self.marker(of: "- Eins", in: byLevel) == .bullet("•"))
        #expect(try self.marker(of: "- Zwei", in: byLevel) == .bullet("◦"))
        #expect(try self.marker(of: "- Drei", in: byLevel) == .bullet("▪"))
        #expect(try self.marker(of: "- [X]", in: byLevel) == nil)
        #expect(try self.marker(of: "[X]", in: byLevel) == .checkbox(shape: "circle", mark: "checkmark", scale: 1.2))
        #expect(try self.marker(of: "1. [ ]", in: byLevel) == nil)
        #expect(try self.color(of: "1. [ ]", in: byLevel) == .secondaryLabelColor)
        let asTyped = NoteStyler(settings: TypographySettings(bullets: .asTyped, checkboxes: .asTyped))
        let plain = asTyped.styled(source)
        #expect(try self.marker(of: "- Eins", in: plain) == nil)
        #expect(try self.marker(of: "[X]", in: plain) == nil)
        #expect(try self.color(of: "[X]", in: plain) == .controlAccentColor)
        #expect(try self.attribute(.link, of: "[X]", in: plain, offset: 2) as? String == NoteStyler.checkboxLink)
        #expect(self.visible(source, asTyped) == source)
    }

    @Test func stylingKeepsAttributesItDoesntOwn() {
        let text = NSMutableAttributedString(string: "Text\n")
        text.addAttribute(.backgroundColor, value: NSColor.yellow, range: NSRange(location: 0, length: 2))
        self.styler.style(text, in: NSRange(location: 1, length: 0), bodyStart: 0, snapshot: DocumentAnalyzerFixture.snapshot("Text\n", theme: self.styler.theme))
        #expect(text.attribute(.backgroundColor, at: 0, effectiveRange: nil) as? NSColor == .yellow)
        #expect(text.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == .labelColor)
    }

    @Test func emphasisIsItalicUnderlinedOrStruckThrough() throws {
        let text = self.styler.styled("Ein /kursiver/ und _unterstrichener_ und +gestrichener+ Satz.\n")
        let italic = try #require(try self.font(of: "kursiver", in: text))
        #expect(NotesFontProvider.isItalic(italic) == true)
        #expect(try self.attribute(.underlineStyle, of: "unterstrichener", in: text) as? Int == NSUnderlineStyle.single.rawValue)
        #expect(try self.attribute(.strikethroughStyle, of: "gestrichener", in: text) as? Int == NSUnderlineStyle.single.rawValue)
        #expect(try self.attribute(.underlineStyle, of: "Satz", in: text) == nil)
        let upright = try #require(try self.font(of: "Ein", in: text))
        #expect(NotesFontProvider.isItalic(upright) == false)
    }

    @Test func familiesWithoutAnItalicLean() {
        let typography = NotesTypography()
        let style = TextStyle(fontFamily: "Monaco", fontSize: 13, italic: true)
        let attributes = typography.attributes(text: style, block: BlockStyle(), language: nil)
        #expect(attributes[.obliqueness] as? CGFloat == NotesTypography.fallbackObliqueness)
        let serif = typography.attributes(text: TextStyle(fontFamily: "System Serif", fontSize: 13, italic: true), block: BlockStyle(), language: nil)
        #expect(serif[.obliqueness] == nil)
    }

    @Test func emphasisMarkersAreHiddenAndOtherCharactersStay() throws {
        // In org, a marker opens only after whitespace or a few punctuation characters, so `/*b*/` would be italic `*b*`.
        let source = "* Kopf *fett*\n- /a *fett* b/ und ~code~ und 2*3\n"
        let text = self.styler.styled(source)
        let string = text.string as NSString
        func isHidden(_ location: Int) -> Bool {
            return (text.attribute(NoteStyler.hiddenMarkerAttribute, at: location, effectiveRange: nil) as? HiddenMarkup)?.kind == .emphasis
        }
        let hidden = (0 ..< string.length).filter(isHidden).map { string.substring(with: NSRange(location: $0, length: 1)) }
        #expect(hidden == ["*", "*", "/", "*", "*", "/", "~", "~"])
        #expect(isHidden(string.range(of: "- ").location) == false)
        #expect(isHidden(string.range(of: "2*3").location + 1) == false)
        let marker = string.range(of: "/a").location
        #expect((text.attribute(.font, at: marker, effectiveRange: nil) as? NSFont)?.pointSize == NoteStyler.hiddenFont.pointSize)
        #expect(text.attribute(.foregroundColor, at: marker, effectiveRange: nil) as? NSColor == .clear)
    }
}
