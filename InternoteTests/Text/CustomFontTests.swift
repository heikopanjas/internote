import AppKit
import IntertextStyle
import Testing

@testable import Internote

@MainActor
struct CustomFontTests {
    @Test(arguments: [
        ("AvenirNext-UltraLight", FontWeight.ultraLight, false), ("AvenirNext-Regular", .regular, false), ("AvenirNext-Medium", .medium, false),
        ("AvenirNext-Bold", .bold, false), ("HelveticaNeue-Light", .light, false), ("Georgia", .regular, false), ("Georgia-Italic", .regular, true)
    ])
    func aFaceComesBackFromItsWeightAndSlant(name: String, weight: FontWeight, isItalic: Bool) throws {
        let custom = try #require(CustomFont(name: name))
        #expect(custom.weight == weight)
        #expect(custom.isItalic == isItalic)
        // What the notes show is the face that was picked.
        let shown = NotesFontProvider.shared.font(family: custom.family, size: 15, weight: custom.weight, italic: custom.isItalic)
        #expect(shown.fontName == name)
    }

    @Test(arguments: ["No Such Font", ".AppleSystemUIFont", ""])
    func missingAndSystemFontsAreRefused(name: String) {
        #expect(CustomFont(name: name) == nil)
    }
}
