import AppKit
import Testing

@testable import Internote

@MainActor
struct PropertiesSettingsViewControllerTests {
    let preferences = Preferences(store: KeyValueStoreDouble())

    @Test func paneIsThePropertiesTab() {
        let pane = PropertiesSettingsViewController(preferences: self.preferences)
        #expect(pane.paneTitle == "Properties")
        #expect(NSImage.symbol(pane.paneSymbolName, accessibilityDescription: "x")?.accessibilityDescription == "x")
        #expect(NSImage.symbol("no.such.symbol") == nil)
        #expect(PropertiesSettingsViewController(coder: NSCoder()) == nil)
        pane.onChange()
    }

    @Test func itShowsAndStoresTheChoices() {
        let pane = PropertiesSettingsViewController(preferences: self.preferences)
        _ = pane.view
        #expect(pane.textSizePopUp.itemTitles == ["Like the Sidebar", "Small", "Medium", "Large"])
        #expect(pane.textSizePopUp.titleOfSelectedItem == "Like the Sidebar")
        #expect(pane.placeButtons.map(\.title) == ["In the properties popup", "In the sidebar", "At the upper right of the note"])
        #expect(pane.placeButtons.map(\.state) == [.on, .off, .off])
        var changes = 0
        pane.onChange = { changes += 1 }
        pane.textSizePopUp.selectItem(withTitle: "Large")
        pane.changed(pane.textSizePopUp)
        #expect(self.preferences.propertiesTextSize == .large)
        #expect(self.preferences.sharingPlaces == [.popup])
        for button in pane.placeButtons {
            button.performClick(nil)
        }
        #expect(self.preferences.sharingPlaces == [.sidebar, .note])
        #expect(changes == 4)
        // All of them can be off.
        self.preferences.sharingPlaces = []
        pane.refresh()
        #expect(pane.placeButtons.allSatisfy { $0.state == .off } == true)
        #expect(pane.textSizePopUp.titleOfSelectedItem == "Large")
    }

    @Test func theSizesAreTheSidebars() {
        #expect(PropertiesTextSize.allCases.map(\.pointSize) == [nil, 11, 13, 15])
    }
}
