import AppKit

@testable import Internote

/// Stands in for the Fonts window; the test picks the fonts.
@MainActor
final class FontChooserStub: FontChoosing {
    private(set) var shown: NSFont?
    private(set) var closeCount = 0
    private var onChange: ((NSFont) -> Void)?

    func show(_ font: NSFont, onChange: @escaping (NSFont) -> Void) {
        self.shown = font
        self.onChange = onChange
    }

    func follow(_ font: NSFont) {
        if self.shown != nil {
            self.shown = font
        }
    }

    func close() {
        self.closeCount += 1
        self.shown = nil
        self.onChange = nil
    }

    func pick(_ font: NSFont) {
        self.onChange?(font)
    }
}
