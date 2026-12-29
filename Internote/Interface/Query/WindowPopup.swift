import AppKit

/// A popup of the main window or the New Note panel.
@MainActor
internal protocol WindowPopup: AnyObject {
    associatedtype Panel: PopupPanel

    var panel: Panel { get }

    func close() -> Void
}

extension WindowPopup {
    internal var isShown: Bool {
        return self.panel.isShown
    }
}
