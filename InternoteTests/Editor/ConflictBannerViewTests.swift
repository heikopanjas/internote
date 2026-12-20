import AppKit
import Testing

@testable import Internote

@MainActor
struct ConflictBannerViewTests {
    @Test func buttonsResolveTheConflict() {
        let banner = ConflictBannerView()
        var choices: [Bool] = []
        banner.onResolve = { choices.append($0) }
        banner.keepButton.performClick(nil)
        banner.useFileButton.performClick(nil)
        #expect(choices == [true, false])
        #expect(banner.messageLabel.stringValue.contains("changed on disk") == true)
        #expect(banner.subviews(of: NSButton.self).map(\.title) == ["Use the File", "Keep My Edits"])
    }

    @Test func bannerIsBuiltInCode() {
        #expect(ConflictBannerView(coder: NSCoder()) == nil)
    }
}
