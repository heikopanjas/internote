import AppKit

/// The main window. Phase B5 fills it with the sidebar, the note list, and the editor.
@MainActor
internal final class MainWindowController {
    internal static let initialSize = NSSize(width: 1_000, height: 640)
    internal static let minimumSize = NSSize(width: 640, height: 400)

    internal let window: NSWindow

    internal init() {
        self.window = NSWindow(
            contentRect: NSRect(origin: .zero, size: Self.initialSize), styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: true)
        self.window.isReleasedWhenClosed = false
        self.window.title = String(localized: "Internote")
        self.window.contentMinSize = Self.minimumSize
        self.window.center()
    }

    internal func show() -> Void {
        self.window.makeKeyAndOrderFront(nil)
    }
}
