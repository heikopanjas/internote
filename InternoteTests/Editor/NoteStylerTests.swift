import AppKit
import IntertextStyle
import Testing

@testable import Internote

@MainActor
struct NoteStylerTests {
    let styler = NoteStyler(theme: NotesTheme.make(from: .standard))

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

    @Test func markupStaysVisibleButDimmed() throws {
        let text = self.styler.styled("* Liste :einkauf:\nEin *fetter* Satz mit [[https://example.com][Link]].\n\n# Kommentar\n")
        #expect(text.string.hasPrefix("* Liste") == true)
        #expect(try self.color(of: "* Liste", in: text) == .secondaryLabelColor)
        #expect(try self.color(of: "Liste", in: text) == .labelColor)
        #expect(try self.color(of: ":einkauf:", in: text) == .secondaryLabelColor)
        #expect(try self.font(of: "Liste", in: text)?.pointSize == 20)
        #expect(try self.font(of: "* Liste", in: text)?.pointSize == 20)
        #expect(try self.attribute(NoteStyler.hiddenMarkerAttribute, of: "*fetter*", in: text) != nil)
        #expect(try self.color(of: "fetter*", in: text) == .labelColor)
        #expect(try self.attribute(.link, of: "Link]]", in: text) as? String == "https://example.com")
        #expect(try self.color(of: "Link]]", in: text) == .controlAccentColor)
        #expect(try self.color(of: "[[https", in: text) == .secondaryLabelColor)
        #expect(try self.color(of: "# Kommentar", in: text) == .secondaryLabelColor)
    }

    @Test func mentionsHaveTheAccentColor() throws {
        let text = self.styler.styled("* Plan @Büro\nÄ *@fett* und #tag, a@b.de =@code= ende\n- [ ] Milch @offen\n- [X] Brot @zu\n")
        for mention in ["@Büro", "@fett", "#tag", "@offen"] {
            #expect(try self.color(of: mention, in: text) == .controlAccentColor)
            #expect(try self.color(of: mention, in: text, offset: mention.utf16.count - 1) == .controlAccentColor)
        }
        #expect(try self.color(of: ", a@b.de", in: text) == .labelColor)
        #expect(try self.color(of: "@b.de", in: text) == .labelColor)
        #expect(try self.color(of: "@code", in: text) != .controlAccentColor)
        #expect(try self.color(of: "@zu", in: text) == .secondaryLabelColor)
    }

    @Test func linesOfABlockShareItsSpacing() throws {
        let text = self.styler.styled("* Titel\nEine Zeile\nund noch eine\n")
        let first = try #require(try self.attribute(.paragraphStyle, of: "Eine Zeile", in: text) as? NSParagraphStyle)
        let second = try #require(try self.attribute(.paragraphStyle, of: "und noch", in: text) as? NSParagraphStyle)
        #expect(first.paragraphSpacing == 0)
        #expect(second.paragraphSpacing == 6)
        #expect(second.paragraphSpacingBefore == 0)
        let heading = try #require(try self.attribute(.paragraphStyle, of: "* Titel", in: text) as? NSParagraphStyle)
        #expect(heading.paragraphSpacingBefore == 20)
    }

    @Test func keywordsAndCheckboxesStandOut() throws {
        let text = self.styler.styled("* TODO Kaufen\n** DONE Erledigt\n- [ ] Milch\n- [X] Brot\n  + [-] Teil\n")
        #expect(try self.color(of: "TODO", in: text) == .controlAccentColor)
        #expect(try self.color(of: "DONE", in: text) == .secondaryLabelColor)
        #expect(try self.font(of: "TODO", in: text)?.pointSize == 11)
        #expect(try self.attribute(.link, of: "[ ]", in: text) as? String == NoteStyler.checkboxLink)
        #expect(try self.attribute(.link, of: "[-]", in: text) as? String == NoteStyler.checkboxLink)
        #expect(try self.color(of: "[X]", in: text) == .controlAccentColor)
        #expect(try self.color(of: "Milch", in: text) == .labelColor)
        #expect(try self.color(of: "Brot", in: text) == .secondaryLabelColor)
        #expect(try self.attribute(.link, of: "- [ ]", in: text) == nil)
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

    @Test func emphasisMarkersAreHiddenButBulletsAndStarsStay() throws {
        // In org, a marker opens only after whitespace or a few punctuation characters, so `/*b*/` would be italic `*b*`.
        let source = "* Kopf *fett*\n- /a *fett* b/ und ~code~ und 2*3\n"
        let text = self.styler.styled(source)
        let string = text.string as NSString
        func isHidden(_ location: Int) -> Bool {
            return text.attribute(NoteStyler.hiddenMarkerAttribute, at: location, effectiveRange: nil) != nil
        }
        let hidden = (0 ..< string.length).filter(isHidden).map { string.substring(with: NSRange(location: $0, length: 1)) }
        #expect(hidden == ["*", "*", "/", "*", "*", "/", "~", "~"])
        #expect(isHidden(0) == false)
        #expect(isHidden(string.range(of: "- ").location) == false)
        #expect(isHidden(string.range(of: "2*3").location + 1) == false)
        let marker = string.range(of: "/a").location
        #expect((text.attribute(.font, at: marker, effectiveRange: nil) as? NSFont)?.pointSize == NoteStyler.hiddenFont.pointSize)
        #expect(text.attribute(.foregroundColor, at: marker, effectiveRange: nil) as? NSColor == .clear)
        let mutable = NSMutableAttributedString(attributedString: text)
        NoteStyler.setMarkersVisible(true, in: mutable, range: NSRange(location: 0, length: mutable.length))
        #expect(mutable.attribute(.foregroundColor, at: marker, effectiveRange: nil) as? NSColor == .secondaryLabelColor)
        #expect(((mutable.attribute(.font, at: marker, effectiveRange: nil) as? NSFont)?.pointSize ?? 0) > 10)
        NoteStyler.setMarkersVisible(false, in: mutable, range: NSRange(location: 0, length: mutable.length))
        #expect(mutable.attribute(.foregroundColor, at: marker, effectiveRange: nil) as? NSColor == .clear)
    }
}
