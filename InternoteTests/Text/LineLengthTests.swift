import AppKit
import Testing

@testable import Internote

@MainActor
struct LineLengthTests {
    static let english = "Most of the letters in the box were older than anyone had expected, and some of them had never been opened before that day. "
    static let german = "Die meisten Briefe in der Kiste waren älter, als alle erwartet hatten, und einige waren bis zu diesem Tag nie geöffnet worden. "

    @Test(arguments: [("Georgia", 15.0), ("Avenir Next", 20), ("Palatino", 11)])
    func linesHoldAboutAsManyCharactersAsChosen(family: String, size: Double) throws {
        let font = NotesFontProvider.shared.font(family: family, size: size)
        for (length, text) in [(LineLength.narrow, Self.english), (.normal, Self.english), (.normal, Self.german), (.wide, Self.german)] {
            let characters = try #require(length.characters)
            let width = LineLength.width(characters: characters, font: font, characterSpacing: 0)
            let string = NSAttributedString(string: String(repeating: text, count: 20), attributes: [.font: font])
            let path = CGPath(rect: CGRect(x: 0, y: 0, width: width, height: 100_000), transform: nil)
            let frame = CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(string), CFRange(), path, nil)
            let lines = try #require(CTFrameGetLines(frame) as? [CTLine]).dropLast()
            let average = Double(lines.reduce(0) { $0 + CTLineGetStringRange($1).length }) / Double(lines.count)
            // Breaking between words leaves a few characters free.
            #expect(abs(average - Double(characters)) < 5)
        }
    }

    @Test func widerLettersNeedAWiderColumnAndTheFullWidthHasNone() {
        let font = NSFont.systemFont(ofSize: 15)
        #expect(LineLength.width(characters: 90, font: font, characterSpacing: 1) > LineLength.width(characters: 90, font: font, characterSpacing: 0) + 80)
        #expect(LineLength.allCases.map(\.characters) == [75, 90, 110, nil])
        #expect(LineLength.allCases.allSatisfy { $0.displayName.isEmpty == false } == true)
        #expect(NoteStyler(settings: TypographySettings(lineLength: .full)).columnWidth == nil)
    }

    @Test func aCustomLengthReplacesTheMenusChoice() {
        var settings = TypographySettings(lineLength: .full)
        settings.customLineLength = 90
        #expect(NoteStyler(settings: settings).columnWidth != nil)
        #expect(NoteStyler(settings: settings).columnWidth == NoteStyler(settings: .standard).columnWidth)
    }
}
