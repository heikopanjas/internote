import AppKit

/// Lets the user pick a font family and a size. `FontPanelChooser` shows the system's Fonts window.
@MainActor
internal protocol FontChoosing: AnyObject {
    /// Opens the window with `font` selected and calls `onChange` with every font the user picks until it closes.
    func show(_ font: NSFont, onChange: @escaping (NSFont) -> Void) -> Void

    /// Selects `font` in an open window, after it was changed elsewhere.
    func follow(_ font: NSFont) -> Void

    func close() -> Void
}
