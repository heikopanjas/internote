import AppKit

/// The panel of the popup for a note's properties. It answers the menu's commands for this note itself: from the New Note panel they
/// would otherwise go on to the note in the main window.
@MainActor
internal final class PropertiesPanel: PopupPanel {
    internal var onSetSharing: (NoteSharing?) -> Void = { _ in }
    /// The note's own sharing, for the check mark in File › Sharing.
    internal var sharing: NoteSharing?
    internal var canSetSharing = false

    @objc internal func setSharing(_ sender: NSMenuItem) -> Void {
        self.onSetSharing(sender.sharing)
    }

    /// File › Properties… closes the popup it opened.
    @objc internal func toggleProperties(_ sender: Any?) -> Void {
        self.onClose()
    }

    /// These are never enabled: the text behind the popup stays as it is, and a draft isn't printed.
    @objc internal func toggleSource(_ sender: Any?) -> Void {}
    @objc internal func printNote(_ sender: Any?) -> Void {}
    @objc internal func exportNote(_ sender: Any?) -> Void {}

    override internal func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
            case #selector(self.setSharing(_:)):
                menuItem.state = self.canSetSharing == true && menuItem.sharing == self.sharing ? .on : .off
                return self.canSetSharing
            case #selector(self.toggleSource(_:)), #selector(self.printNote(_:)), #selector(self.exportNote(_:)):
                return false
            default:
                return super.validateMenuItem(menuItem)
        }
    }
}
