import AppKit
import Testing

@testable import Internote

@MainActor
struct NoteBannerViewTests {
    let banner = NoteBannerView()

    /// The titles of the buttons that show.
    var choices: [String] {
        return self.banner.subviews(of: NSButton.self).filter { $0.isHidden == false }.map(\.title)
    }

    @Test func buttonsResolveTheConflict() {
        #expect(self.banner.isHidden == true)
        var choices: [Bool] = []
        self.banner.onResolve = { choices.append($0) }
        self.banner.show(.conflict)
        self.banner.keepButton.performClick(nil)
        self.banner.useFileButton.performClick(nil)
        #expect(choices == [true, false])
        #expect(self.banner.isHidden == false)
        #expect(self.banner.messageLabel.stringValue.contains("changed on disk") == true)
        #expect(self.choices == ["Use the File", "Keep My Edits"])
    }

    @Test func aFailedSaveSaysWhyAndOffersAnotherTry() {
        var tries = 0
        self.banner.onRetry = { tries += 1 }
        self.banner.show(.saveFailed("The disk is full."))
        self.banner.retryButton.performClick(nil)
        #expect(tries == 1)
        #expect(self.banner.messageLabel.stringValue == "Internote couldn't save this note. The disk is full.")
        #expect(self.choices == ["Try Again"])
        self.banner.show(nil)
        #expect(self.banner.isHidden == true)
    }

    @Test func bannerIsBuiltInCode() {
        #expect(NoteBannerView(coder: NSCoder()) == nil)
    }
}
