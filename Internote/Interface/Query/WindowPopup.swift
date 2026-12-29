import AppKit

/// A popup that hangs from a button in the title bar of the main window or the New Note panel.
@MainActor
internal protocol WindowPopup: AnyObject {
    associatedtype Panel: PopupPanel

    var panel: Panel { get }

    func show(over window: NSWindow, under anchor: NSView) -> Void
    func close() -> Void
}

extension WindowPopup {
    internal var isShown: Bool {
        return self.panel.isShown
    }
}
