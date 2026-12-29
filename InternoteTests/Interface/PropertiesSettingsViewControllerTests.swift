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

    @Test func everyPropertyHasAPlace() throws {
        let pane = PropertiesSettingsViewController(preferences: self.preferences)
        _ = pane.view
        #expect(pane.placePopUps.count == NoteProperty.allCases.count)
        #expect(pane.placePopUps.allSatisfy { $0.itemTitles == ["In the popup", "In the note header", "In both"] } == true)
        let standard = ["In the popup", "In the note header", "In the popup", "In the popup", "In the popup", "In the popup"]
        #expect(pane.placePopUps.map(\.titleOfSelectedItem) == standard)
        let labels = pane.view.subviews(of: NSTextField.self).map(\.stringValue)
        #expect(NoteProperty.allCases.allSatisfy { labels.contains($0.label) } == true)
        var changes = 0
        pane.onChange = { changes += 1 }
        for (index, popUp) in pane.placePopUps.enumerated() {
            popUp.selectItem(at: index % 3)
            NSApplication.shared.sendAction(try #require(popUp.action), to: popUp.target, from: popUp)
        }
        #expect(changes == 6)
        let display = self.preferences.propertiesDisplay
        #expect(NoteProperty.allCases.map { display[$0] } == [.popup, .header, .both, .popup, .header, .both])
        self.preferences.propertyPlaces = [.file: .both]
        pane.refresh()
        #expect(pane.placePopUps.map(\.titleOfSelectedItem) == standard.enumerated().map { $0 == 4 ? "In both" : $1 })
    }

    @Test func theTextSizeAndTheLocksAreStored() {
        let pane = PropertiesSettingsViewController(preferences: self.preferences)
        _ = pane.view
        #expect(pane.textSizePopUp.itemTitles == ["Like the Sidebar", "Small", "Medium", "Large"])
        #expect(pane.textSizePopUp.titleOfSelectedItem == "Like the Sidebar")
        #expect(pane.locksButton.state == .off)
        pane.textSizePopUp.selectItem(withTitle: "Large")
        pane.changed(pane.textSizePopUp)
        #expect(self.preferences.propertiesTextSize == .large)
        pane.locksButton.performClick(nil)
        #expect(self.preferences.showsSidebarLocks == true)
        #expect(self.preferences.propertiesDisplay == PropertiesDisplay())
        self.preferences.showsSidebarLocks = false
        pane.refresh()
        #expect(pane.locksButton.state == .off)
        #expect(pane.textSizePopUp.titleOfSelectedItem == "Large")
    }

    @Test func everyPropertyShowsSomewhere() {
        #expect(PropertyPlace.allCases.map(\.isInHeader) == [false, true, true])
        #expect(PropertyPlace.allCases.map(\.isInPopup) == [true, false, true])
    }

    @Test func theSizesAreTheSidebars() {
        #expect(PropertiesTextSize.allCases.map(\.pointSize) == [nil, 11, 13, 15])
    }
}
