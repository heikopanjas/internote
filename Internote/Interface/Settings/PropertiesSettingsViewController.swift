import AppKit

/// The Properties tab: the size of the text in the popup for a note's properties, and for each property whether it shows there, in the note
/// header, or in both.
@MainActor
internal final class PropertiesSettingsViewController: NSViewController, SettingsPane {
    internal let textSizePopUp = NSPopUpButton()
    /// One for each property, in their order.
    internal let placePopUps = NoteProperty.allCases.map { _ in NSPopUpButton() }
    internal let locksButton = NSButton(checkboxWithTitle: String(localized: "Show a lock beside marked notes in the sidebar"), target: nil, action: nil)
    /// Called after a choice was stored.
    internal var onChange: () -> Void = {}

    private let preferences: Preferences

    internal init(preferences: Preferences) {
        self.preferences = preferences
        super.init(nibName: nil, bundle: nil)
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    internal var paneTitle: String {
        return String(localized: "Properties")
    }

    internal var paneSymbolName: String {
        return "note.properties"
    }

    override internal func loadView() {
        self.textSizePopUp.addItems(withTitles: PropertiesTextSize.allCases.map(\.displayName))
        for popUp in self.placePopUps {
            popUp.addItems(withTitles: PropertyPlace.allCases.map(\.displayName))
        }
        for control in [self.textSizePopUp, self.locksButton] + self.placePopUps {
            control.target = self
            control.action = #selector(self.changed(_:))
        }
        var rows: [[NSView]] = [[SettingsLayout.label(String(localized: "Text Size in Popup:")), self.textSizePopUp]]
        for (property, popUp) in zip(NoteProperty.allCases, self.placePopUps) {
            rows.append([SettingsLayout.label(property.label), popUp])
            if property == .sharing {
                rows.append([NSGridCell.emptyContentView, self.locksButton])
            }
        }
        let grid = SettingsLayout.grid(rows)
        SettingsLayout.startGroup(at: 1, in: grid)
        self.view = SettingsLayout.container(for: grid, isCentered: true)
        self.refresh()
    }

    internal func refresh() -> Void {
        self.textSizePopUp.selectItem(withTitle: self.preferences.propertiesTextSize.displayName)
        self.locksButton.state = self.preferences.showsSidebarLocks == true ? .on : .off
        let display = self.preferences.propertiesDisplay
        for (property, popUp) in zip(NoteProperty.allCases, self.placePopUps) {
            popUp.selectItem(withTitle: display[property].displayName)
        }
    }

    @objc internal func changed(_ sender: Any?) -> Void {
        for size in PropertiesTextSize.allCases where size.displayName == self.textSizePopUp.titleOfSelectedItem {
            self.preferences.propertiesTextSize = size
        }
        self.preferences.showsSidebarLocks = self.locksButton.state == .on
        let places = zip(NoteProperty.allCases, self.placePopUps).map { property, popUp in
            return (property, PropertyPlace.allCases[popUp.indexOfSelectedItem])
        }
        self.preferences.propertyPlaces = Dictionary(uniqueKeysWithValues: places)
        self.onChange()
    }
}
