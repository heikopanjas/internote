import AppKit
import Testing

@testable import Internote

@MainActor
struct AboutSettingsViewControllerTests {
    let updater = UpdaterSpy()

    func makePane(updatesEnabled: Bool = true) -> AboutSettingsViewController {
        let pane = AboutSettingsViewController(info: TestEnvironment.info, updater: self.updater, updatesEnabled: updatesEnabled)
        _ = pane.view
        return pane
    }

    @Test func showsTheAppDetails() {
        let pane = self.makePane()
        let texts = pane.view.subviews(of: NSTextField.self).map(\.stringValue)
        #expect(texts.contains("Internote") == true)
        #expect(texts.contains("Version 1.2.0 (42)") == true)
        #expect(texts.contains("Copyright © Heiko Panjas") == true)
        #expect(pane.paneTitle == "About")
        #expect(pane.paneSymbolName == "info.circle")
    }

    @Test func checkForUpdatesFollowsSparkle() {
        let pane = self.makePane()
        #expect(pane.checkForUpdatesButton.isEnabled == true)
        self.updater.canCheckForUpdates = false
        #expect(pane.checkForUpdatesButton.isEnabled == false)
        pane.checkForUpdatesButton.performClick(nil)
        self.updater.canCheckForUpdates = true
        pane.checkForUpdatesButton.performClick(nil)
        #expect(self.updater.checkCount == 1)
    }

    @Test func checkboxesChangeSparklesSettings() {
        let pane = self.makePane()
        #expect(pane.automaticChecksCheckbox.state == .off)
        #expect(pane.automaticDownloadsCheckbox.isEnabled == false)
        pane.automaticChecksCheckbox.performClick(nil)
        #expect(self.updater.automaticallyChecksForUpdates == true)
        #expect(pane.automaticDownloadsCheckbox.isEnabled == true)
        pane.automaticDownloadsCheckbox.performClick(nil)
        #expect(self.updater.automaticallyDownloadsUpdates == true)
        #expect(pane.automaticDownloadsCheckbox.state == .on)
        #expect(pane.developmentNote.isHidden == true)
    }

    @Test func developmentBuildsDisableAutomaticUpdates() {
        self.updater.automaticallyChecksForUpdates = true
        let pane = self.makePane(updatesEnabled: false)
        #expect(pane.automaticChecksCheckbox.state == .on)
        #expect(pane.automaticChecksCheckbox.isEnabled == false)
        #expect(pane.automaticDownloadsCheckbox.isEnabled == false)
        #expect(pane.developmentNote.isHidden == false)
    }

    @Test func cannotBeDecoded() {
        #expect(AboutSettingsViewController(coder: NSCoder()) == nil)
    }

    @Test func unloadedPaneSkipsRefreshing() {
        let pane = AboutSettingsViewController(info: TestEnvironment.info, updater: self.updater, updatesEnabled: true)
        pane.refresh()
        #expect(pane.isViewLoaded == false)
    }
}
