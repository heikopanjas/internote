import AppKit
import Testing

@testable import Internote

@MainActor
struct ReadingFontTests {
    @Test func readingFontIsTheSystemSerif() {
        let font = ReadingFont.font(size: ReadingFont.inputSize)
        #expect(font.pointSize == ReadingFont.inputSize)
        #expect(font.fontName != NSFont.systemFont(ofSize: ReadingFont.inputSize).fontName)
        #expect(ReadingFont.font(size: ReadingFont.titleSize, weight: .medium).pointSize == ReadingFont.titleSize)
    }

    @Test func systemFontStandsInWithoutTheSerifDesign() {
        #expect(ReadingFont.font(size: 12, weight: .bold, design: { _ in nil }) == NSFont.systemFont(ofSize: 12, weight: .bold))
    }
}
