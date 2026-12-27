import AppKit
import Testing

@testable import Internote

/// The Fonts window and its manager belong to the whole app, so these tests run one after the other.
@MainActor
@Suite(.serialized)
struct FontPanelChooserTests {
    let chooser = FontPanelChooser()
    let georgia = NSFont(name: "Georgia", size: 15)

    @Test func picksReachTheCallerUntilTheWindowCloses() throws {
        var picked: [NSFont] = []
        self.chooser.show(try #require(self.georgia)) { picked.append($0) }
        #expect(NSFontPanel.shared.isVisible == true)
        #expect(NSFontManager.shared.target === self.chooser)
        #expect(NSFontManager.shared.selectedFont?.familyName == "Georgia")
        self.chooser.changeFont(nil)
        #expect(picked.count == 1)
        let larger = try #require(NSFont(name: "Georgia", size: 20))
        self.chooser.follow(larger)
        #expect(NSFontManager.shared.selectedFont?.pointSize == 20)
        self.chooser.close()
        #expect(NSFontPanel.shared.isVisible == false)
        #expect(NSFontManager.shared.target == nil)
        self.chooser.changeFont(nil)
        #expect(picked.count == 1)
    }

    @Test func aClosedWindowIsLeftAlone() throws {
        self.chooser.follow(try #require(self.georgia))
        self.chooser.close()
        #expect(NSFontPanel.sharedFontPanelExists == false || NSFontPanel.shared.isVisible == false)
    }
}
