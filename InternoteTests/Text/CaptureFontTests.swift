import AppKit
import Testing

@testable import Internote

@MainActor
struct CaptureFontTests {
    @Test func readingFontIsTheSystemSerifAtTheInputSize() {
        let font = CaptureFont.font()
        #expect(font.pointSize == CaptureFont.size)
        #expect(font.fontName != NSFont.systemFont(ofSize: CaptureFont.size).fontName)
    }

    @Test func systemFontStandsInWithoutTheSerifDesign() {
        #expect(CaptureFont.font(design: { _ in nil }) == NSFont.systemFont(ofSize: CaptureFont.size))
    }
}
