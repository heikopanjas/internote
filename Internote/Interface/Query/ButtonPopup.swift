import AppKit

/// A popup that hangs from a button in the title bar.
@MainActor
internal protocol ButtonPopup: WindowPopup {
    func show(over window: NSWindow, under anchor: NSView) -> Void
}
