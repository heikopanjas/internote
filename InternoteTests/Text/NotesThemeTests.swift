import AppKit
import IntertextCore
import IntertextPresentation
import IntertextStyle
import Testing

@testable import Internote

@MainActor
struct NotesThemeTests {
    @Test func themeFollowsTheSettings() {
        var settings = TypographySettings()
        settings.textSize = .large
        settings.paragraphSpacing = .relaxed
        settings.characterSpacing = .wide
        settings.figures = .oldStyle
        settings.alignment = .justified
        settings.ligatures = false
        let theme = NotesTheme.make(from: settings)
        let heading = Block.heading(Heading(level: 1, title: [.text("H")]))
        let code = Block.codeBlock(CodeBlock(text: "x"))
        let paragraph = Block.paragraph(Paragraph(inlines: [.text("P")]))
        let list = Block.list(ListBlock(kind: .unordered, items: [ListItem(blocks: [paragraph])]))
        let styled = theme.resolve(Document(blocks: [paragraph, heading, code, list, .heading(Heading(level: 4, title: []))]))
        #expect(styled.textStyle.fontFamily == "System Serif")
        #expect(abs(styled.textStyle.fontSize - 15 * 1.15) < 0.0001)
        #expect(styled.textStyle.numberStyle == .oldStyle)
        #expect(styled.textStyle.ligatures == false)
        #expect(abs(styled.textStyle.tracking - 0.05 * 15 * 1.15) < 0.0001)
        #expect(styled.blocks[0].blockStyle == BlockStyle(marginAfter: 9 * 1.15, alignment: .justified, hyphenation: true))
        #expect(abs(styled.blocks[1].textStyle.fontSize - 20 * 1.15) < 0.0001)
        // 1.75 lines, and more with relaxed paragraphs.
        #expect(abs(styled.blocks[1].blockStyle.marginBefore - 1.75 * 15 * 1.15 * 1.2 * 1.3 * 1.3) < 0.0001)
        #expect(styled.blocks[2].textStyle.fontFamily == "System Mono")
        #expect(styled.blocks[2].textStyle.ligatures == false)
        #expect(styled.blocks[3].blockStyle.indent == 24)
        #expect(styled.blocks[4].textStyle.fontWeight == .semibold)
    }

    @Test func customValuesReplaceTheMenusChoices() throws {
        var settings = TypographySettings(textSize: .small, lineSpacing: .loose, paragraphSpacing: .relaxed, characterSpacing: .wide)
        settings.customFont = CustomFont(name: "HelveticaNeue-Light")
        settings.customTextSize = 30
        settings.customLineSpacing = CustomLineSpacing(multiple: 1.2)
        settings.customParagraphSpacing = CustomParagraphSpacing(before: 0.1, after: 0.5)
        settings.customCharacterSpacing = 0.01
        let paragraph = Block.paragraph(Paragraph(inlines: [.text("P")]))
        let styled = NotesTheme.make(from: settings).resolve(Document(blocks: [paragraph, .heading(Heading(level: 1, title: []))]))
        #expect(styled.textStyle.fontFamily == "Helvetica Neue")
        #expect(styled.textStyle.fontWeight == .light)
        #expect(styled.textStyle.italic == false)
        #expect(styled.textStyle.fontSize == 30)
        #expect(styled.textStyle.lineHeight == .multiple(1.2))
        #expect(abs(styled.textStyle.tracking - 0.3) < 0.0001)
        #expect(abs(styled.blocks[0].blockStyle.marginAfter - 15) < 0.0001)
        #expect(abs(styled.blocks[0].blockStyle.marginBefore - 3) < 0.0001)
        #expect(styled.blocks[1].textStyle.fontSize == 40)
    }

    @Test(arguments: [("AvenirNext-Regular", FontWeight.semibold), ("AvenirNext-Medium", .bold), ("AvenirNext-DemiBold", .heavy), ("AvenirNext-Bold", .black)])
    func headingsStandOutFromAnyWeight(name: String, expected: FontWeight) {
        var settings = TypographySettings()
        settings.customFont = CustomFont(name: name)
        let styled = NotesTheme.make(from: settings).resolve(Document(blocks: [.heading(Heading(level: 1, title: []))]))
        #expect(styled.blocks[0].textStyle.fontWeight == expected)
    }

    @Test func keywordStyleComesFromTheKeywordRules() {
        let theme = NotesTheme.make(from: .standard)
        let heading = TextStyle(fontFamily: "System Serif", fontSize: 20, fontWeight: .semibold)
        let todo = NotesTheme.keywordStyle("TODO", in: theme, heading: heading)
        #expect(todo.fontFamily == "System")
        #expect(todo.fontSize == 11)
        #expect(todo.tracking == 0.6)
        #expect(NotesTheme.keywordStyle("NEXT", in: theme, heading: heading) == heading)
    }

    @Test func typographyMapsStylesToAttributes() throws {
        let typography = NotesTypography()
        let style = TextStyle(fontFamily: "System", fontSize: 15, lineHeight: .fixed(20), tracking: 0.3, ligatures: false)
        let block = BlockStyle(marginBefore: 4, marginAfter: 6, indent: 10, alignment: .justified, hyphenation: true)
        let attributes = typography.attributes(text: style, block: block, language: "de")
        #expect(attributes[.kern] as? Double == 0.3)
        #expect(attributes[.ligature] as? Int == 0)
        #expect(attributes[NotesTypography.languageAttribute] as? String == "de")
        let paragraph = try #require(attributes[.paragraphStyle] as? NSParagraphStyle)
        #expect(paragraph.minimumLineHeight == 20)
        #expect(paragraph.maximumLineHeight == 20)
        #expect(paragraph.paragraphSpacingBefore == 4)
        #expect(paragraph.headIndent == 10)
        #expect(paragraph.alignment == .justified)
        #expect(paragraph.hyphenationFactor == 1)
        let plain = typography.attributes(text: TextStyle.builtInDefault, block: BlockStyle(), language: nil)
        #expect(plain[.kern] == nil)
        #expect(plain[NotesTypography.languageAttribute] == nil)
        #expect(plain[.ligature] as? Int == 1)
        #expect((plain[.paragraphStyle] as? NSParagraphStyle)?.lineHeightMultiple == 1)
    }

    @Test(arguments: [
        (RunDecoration.link(destination: "id:x", address: nil), NSColor.controlAccentColor), (.raw, .secondaryLabelColor), (.code, .labelColor),
        (.image(source: "a.png"), .labelColor)
    ])
    func runDecorationsColorTheText(decoration: RunDecoration, color: NSColor) {
        let run = PresentationRun(text: "x", textStyle: .builtInDefault, decorations: [decoration])
        let block = PresentationBlock(kind: .paragraph, textStyle: .builtInDefault, runs: [run])
        #expect(NotesTypography().attributes(for: run, in: block, language: nil)[.foregroundColor] as? NSColor == color)
    }
}
