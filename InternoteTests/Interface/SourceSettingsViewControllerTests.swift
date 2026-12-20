import AppKit
import Testing

@testable import Internote

@MainActor
struct SourceSettingsViewControllerTests {
    let store = KeyValueStoreDouble()
    let families = ["System Mono", "Menlo", "Triplicate A Code"]

    func make() -> (SourceSettingsViewController, Preferences) {
        let preferences = Preferences(store: self.store)
        return (SourceSettingsViewController(preferences: preferences, families: self.families), preferences)
    }

    @Test func menusShowTheSavedSettingsAndThePreviewUsesThem() {
        let (pane, preferences) = self.make()
        pane.refresh()
        #expect(pane.paneTitle == "Source")
        #expect(pane.paneSymbolName == "chevron.left.forwardslash.chevron.right")
        preferences.sourceSettings = SourceSettings(fontFamily: "Menlo", textSize: .small, lineSpacing: .compact)
        _ = pane.view
        #expect(pane.fontPopUp.itemArray.map(\.title) == ["SF Mono", "Menlo", "Triplicate A Code"])
        #expect(pane.fontPopUp.indexOfSelectedItem == 1)
        #expect(pane.textSizePopUp.indexOfSelectedItem == 0)
        #expect(pane.lineSpacingPopUp.indexOfSelectedItem == 0)
        #expect(pane.restoreDefaultsButton.isEnabled == true)
        #expect(pane.previewView.string.contains("#+TITLE: Wochenendeinkauf") == true)
        let font = pane.previewView.textStorage?.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        #expect(font?.familyName == "Menlo")
        #expect(SourceSettingsViewController(coder: NSCoder()) == nil)
    }

    @Test func changesAreSavedAndReported() {
        let (pane, preferences) = self.make()
        var changes = 0
        pane.onChange = { changes += 1 }
        _ = pane.view
        pane.fontPopUp.selectItem(at: 2)
        pane.textSizePopUp.selectItem(withTitle: "Large")
        pane.lineSpacingPopUp.selectItem(withTitle: "Loose")
        pane.paragraphSpacingPopUp.selectItem(withTitle: "Relaxed")
        pane.characterSpacingPopUp.selectItem(withTitle: "Wide")
        pane.settingChanged(nil)
        #expect(
            preferences.sourceSettings
                == SourceSettings(fontFamily: "Triplicate A Code", textSize: .large, lineSpacing: .loose, paragraphSpacing: .relaxed, characterSpacing: .wide))
        // Menus without a selection keep the saved choice.
        for popUp in pane.popUps {
            popUp.selectItem(at: -1)
        }
        pane.settingChanged(nil)
        #expect(preferences.sourceSettings.fontFamily == "Triplicate A Code")
        #expect(preferences.sourceSettings.characterSpacing == .wide)
        pane.restoreDefaults(nil)
        #expect(preferences.sourceSettings == SourceSettings.standard(families: self.families))
        #expect(pane.restoreDefaultsButton.isEnabled == false)
        #expect(changes == 3)
        SourceSettingsViewController(preferences: preferences).onChange()
    }

    @Test func aFamilyThatIsGoneSelectsNothing() {
        let (pane, preferences) = self.make()
        preferences.sourceSettings = SourceSettings(fontFamily: "Gone Mono")
        _ = pane.view
        #expect(pane.fontPopUp.indexOfSelectedItem == -1)
        pane.settingChanged(nil)
        #expect(preferences.sourceSettings.fontFamily == "Gone Mono")
    }
}
