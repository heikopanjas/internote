import AppKit
import Testing

@testable import Internote

@MainActor
struct TypographySettingsViewControllerTests {
    static let changed = TypographySettings(
        readingFont: .charter, textSize: .large, figures: .oldStyle, lineSpacing: .loose, paragraphSpacing: .compact, characterSpacing: .tight,
        alignment: .justified, hyphenation: false, ligatures: false, bullets: .byLevel, checkboxes: .circle, checkboxSize: .large)

    let preferences = Preferences(store: KeyValueStoreDouble())

    func makeController() -> TypographySettingsViewController {
        let controller = TypographySettingsViewController(preferences: self.preferences)
        _ = controller.view
        return controller
    }

    @Test func paneIsNamedAndArchivesAreRefused() {
        #expect(TypographySettingsViewController(coder: NSCoder()) == nil)
        #expect(self.makeController().paneTitle == "Typography")
        #expect(self.makeController().paneSymbolName == "textformat")
    }

    @Test func controlsShowTheStandardSettings() {
        let controller = self.makeController()
        #expect(controller.popUps.map(\.titleOfSelectedItem) == ["New York", "Medium", "Lining", "Normal", "Normal", "Normal", "Left", "• Bullet", "Square", "Medium"])
        #expect(controller.hyphenationCheckbox.state == .on)
        #expect(controller.restoreDefaultsButton.isEnabled == false)
        let georgia = controller.readingFontPopUp.item(withTitle: "Georgia")?.attributedTitle
        #expect((georgia?.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)?.familyName == "Georgia")
    }

    @Test func changesAreSavedShownAndReported() {
        let controller = self.makeController()
        var changes = 0
        controller.onChange = { changes += 1 }
        controller.readingFontPopUp.selectItem(withTitle: "Charter")
        controller.textSizePopUp.selectItem(withTitle: "Large")
        controller.ligaturesCheckbox.state = .off
        controller.settingChanged(controller.textSizePopUp)
        let saved = self.preferences.typographySettings
        #expect(saved.readingFont == .charter)
        #expect(saved.textSize == .large)
        #expect(saved.ligatures == false)
        #expect(changes == 1)
        #expect(controller.restoreDefaultsButton.isEnabled == true)
        let heading = controller.previewView.attributedString().attribute(.font, at: 2, effectiveRange: nil) as? NSFont
        #expect(heading?.familyName == "Charter")
    }

    @Test func restoreDefaultsAndMenusWithoutSelection() {
        self.preferences.typographySettings = Self.changed
        let controller = self.makeController()
        for popUp in controller.popUps {
            popUp.removeAllItems()
        }
        controller.settingChanged(nil)
        #expect(self.preferences.typographySettings == Self.changed)
        controller.restoreDefaults(nil)
        #expect(self.preferences.typographySettings == .standard)
    }

    @Test func checkboxesAsTypedHaveNoSize() {
        let controller = self.makeController()
        #expect(controller.checkboxSizePopUp.isEnabled == true)
        controller.checkboxesPopUp.selectItem(withTitle: "As Typed")
        controller.settingChanged(controller.checkboxesPopUp)
        #expect(controller.checkboxSizePopUp.isEnabled == false)
    }

    @Test func previewShowsTheSampleNote() {
        let preview = TypographySettingsViewController.preview(.standard).string
        #expect(preview.hasPrefix("* Wochenendeinkauf") == true)
        #expect(preview.contains("Kartoffeln, 2 kg") == true)
    }

    @Test func refreshWaitsForTheView() {
        let controller = TypographySettingsViewController(preferences: self.preferences)
        controller.refresh()
        #expect(controller.isViewLoaded == false)
    }
}
