import AppKit

/// The floating capture panel. It never activates the app, so the app the user was in keeps focus and gets it back when the
/// panel closes; it joins every space, full-screen ones included.
///
/// ⌘↩ saves, ⌘L toggles a checklist line, and Escape or the close button cancel.
@MainActor
internal final class CapturePanel: NSPanel {
    internal static let size = NSSize(width: 560, height: 320)

    internal var onSave: () -> Void = {}
    internal var onCancel: () -> Void = {}
    internal var onToggleChecklist: () -> Void = {}

    internal init() {
        super.init(
            contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.titled, .closable, .nonactivatingPanel], backing: .buffered, defer: true)
        self.isFloatingPanel = true
        self.level = .floating
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        self.hidesOnDeactivate = false
        self.becomesKeyOnlyIfNeeded = false
        self.isReleasedWhenClosed = false
        self.title = String(localized: "New Note")
    }

    override internal var canBecomeKey: Bool {
        return true
    }

    override internal func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown, event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command else {
            return super.performKeyEquivalent(with: event)
        }
        switch event.charactersIgnoringModifiers {
            case "\r", "\u{3}":
                self.onSave()
                return true
            case "l":
                self.onToggleChecklist()
                return true
            default:
                return super.performKeyEquivalent(with: event)
        }
    }

    override internal func cancelOperation(_ sender: Any?) {
        self.onCancel()
    }

    /// The close button cancels too, keeping the draft.
    override internal func performClose(_ sender: Any?) {
        self.onCancel()
    }
}
