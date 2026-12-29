import AppKit

/// The Properties tab: the size of the text in the popup for a note's properties, and where the interface shows a note's sharing.
@MainActor
internal final class PropertiesSettingsViewController: NSViewController, SettingsPane {
    internal let textSizePopUp = NSPopUpButton()
    /// One for each `SharingPlace`, in its order.
    internal let placeButtons = SharingPlace.allCases.map { NSButton(checkboxWithTitle: $0.displayName, target: nil, action: nil) }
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
        for control in [self.textSizePopUp] + self.placeButtons {
            control.target = self
            control.action = #selector(self.changed(_:))
        }
        let places = self.placeButtons.enumerated().map { index, button in
            return [index == 0 ? SettingsLayout.label(String(localized: "Show Sharing:")) : NSGridCell.emptyContentView, button]
        }
        let note = SettingsLayout.note(
            String(localized: "The sidebar shows it only for notes with a sharing of their own. File > Sharing and a note's context menu in the sidebar change it in every case."))
        let grid = SettingsLayout.grid([[SettingsLayout.label(String(localized: "Text Size in Popup:")), self.textSizePopUp]] + places + [[NSGridCell.emptyContentView, note]])
        SettingsLayout.startGroup(at: 1, in: grid)
        self.view = SettingsLayout.container(for: grid, isCentered: true)
        self.refresh()
    }

    internal func refresh() -> Void {
        self.textSizePopUp.selectItem(withTitle: self.preferences.propertiesTextSize.displayName)
        for (place, button) in zip(SharingPlace.allCases, self.placeButtons) {
            button.state = self.preferences.sharingPlaces.contains(place) == true ? .on : .off
        }
    }

    @objc internal func changed(_ sender: Any?) -> Void {
        for size in PropertiesTextSize.allCases where size.displayName == self.textSizePopUp.titleOfSelectedItem {
            self.preferences.propertiesTextSize = size
        }
        self.preferences.sharingPlaces = Set(zip(SharingPlace.allCases, self.placeButtons).filter { $1.state == .on }.map(\.0))
        self.onChange()
    }
}
