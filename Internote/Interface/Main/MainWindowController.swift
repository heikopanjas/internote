import AppKit

/// The main window. Phase B5 fills it with the sidebar, the note list, and the editor; until then its subtitle counts the notes.
@MainActor
internal final class MainWindowController: NSObject, NSWindowDelegate {
    internal static let initialSize = NSSize(width: 1_000, height: 640)
    internal static let minimumSize = NSSize(width: 640, height: 400)

    internal let window: NSWindow
    /// Called when the user closes the window.
    internal var onClose: () -> Void = {}

    override internal init() {
        self.window = NSWindow(
            contentRect: NSRect(origin: .zero, size: Self.initialSize), styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: true)
        super.init()
        self.window.isReleasedWhenClosed = false
        self.window.title = String(localized: "Internote")
        self.window.contentMinSize = Self.minimumSize
        self.window.delegate = self
        self.window.center()
    }

    internal func show() -> Void {
        self.window.makeKeyAndOrderFront(nil)
    }

    internal func showNoteCount(_ count: Int) -> Void {
        self.window.subtitle = String(AttributedString(localized: "^[\(count) note](inflect: true)").characters)
    }

    internal func windowWillClose(_ notification: Notification) {
        self.onClose()
    }
}
