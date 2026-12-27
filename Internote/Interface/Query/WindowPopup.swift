import AppKit

/// A popup that hangs from a button of the main window's title bar.
@MainActor
internal protocol WindowPopup: AnyObject {
    var panel: PopupPanel { get }
    var isShown: Bool { get }

    func show(over window: NSWindow, under anchor: NSView) -> Void
    func close() -> Void
}
