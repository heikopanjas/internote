import AppKit

/// The floating capture panel. It never activates the app, so the app the user was in keeps focus and gets it back when the
/// panel closes; it joins every space, full-screen ones included.
///
/// ⌘↩ saves, ⇧⌘L turns lines into a checklist and ⌥⌘L into a list, and ⌘L opens the link field, all also from the title, ⌘. switches between the note and its source, and Escape or the close button cancel.
@MainActor
internal final class CapturePanel: NSPanel {
    internal static let size = NSSize(width: 1120, height: 640)

    internal var onSave: () -> Void = {}
    internal var onCancel: () -> Void = {}
    internal var onToggleList: (ListItemEdit.Kind) -> Void = { _ in }
    internal var onInsertLink: () -> Void = {}
    internal var onToggleSource: () -> Void = {}
    internal var onSetSharing: (NoteSharing?) -> Void = { _ in }
    internal var onToggleProperties: () -> Void = {}
    /// Called when the panel gets the keyboard.
    internal var onBecomeKey: () -> Void = {}
    /// Drawn like the main window's, and part of the panel's content.
    internal let titleBar = CaptureTitleBarView()
    /// The draft's own sharing, for the check mark in File › Sharing.
    internal var sharing: NoteSharing?
    /// Whether the text shows as source, for the title of View › Show Source.
    internal var isShowingSource = false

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
        CaptureTitleBarView.prepare(self)
        self.setContentSize(Self.size)
    }

    override internal var canBecomeKey: Bool {
        return true
    }

    override internal func becomeKey() {
        super.becomeKey()
        CaptureTitleBarView.placeButtons(of: self)
        self.onBecomeKey()
    }

    override internal func resignKey() {
        super.resignKey()
        CaptureTitleBarView.placeButtons(of: self)
    }

    override internal func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if event.type == .keyDown, event.charactersIgnoringModifiers?.lowercased() == "l", modifiers == [.command, .option] || modifiers == [.command, .shift] {
            self.onToggleList(modifiers.contains(.option) == true ? .item : .checkbox)
            return true
        }
        guard event.type == .keyDown, modifiers == .command else {
            return super.performKeyEquivalent(with: event)
        }
        switch event.charactersIgnoringModifiers {
            case "\r", "\u{3}":
                self.onSave()
                return true
            case "l":
                self.onInsertLink()
                return true
            case ".":
                self.onToggleSource()
                return true
            default:
                return super.performKeyEquivalent(with: event)
        }
    }

    /// View › Show Source while the panel is the key window; without this the item would reach the main window's note.
    @objc internal func toggleSource(_ sender: Any?) {
        self.onToggleSource()
    }

    /// File › Sharing while the panel is the key window, for the draft.
    @objc internal func setSharing(_ sender: NSMenuItem) {
        self.onSetSharing(sender.sharing)
    }

    /// File › Properties… while the panel is the key window, for the draft.
    @objc internal func toggleProperties(_ sender: Any?) {
        self.onToggleProperties()
    }

    /// A draft isn't printed. Without these the menu items would reach the main window's note.
    @objc internal func printNote(_ sender: Any?) {}
    @objc internal func exportNote(_ sender: Any?) {}

    override internal func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(self.printNote(_:)) || menuItem.action == #selector(self.exportNote(_:)) {
            return false
        }
        if menuItem.action == #selector(self.setSharing(_:)) {
            menuItem.state = menuItem.sharing == self.sharing ? .on : .off
            return true
        }
        guard menuItem.action == #selector(self.toggleSource(_:)) else {
            return super.validateMenuItem(menuItem)
        }
        menuItem.title = self.isShowingSource == true ? String(localized: "Hide Source") : String(localized: "Show Source")
        return true
    }

    override internal func cancelOperation(_ sender: Any?) {
        self.onCancel()
    }

    /// The close button cancels too, keeping the draft.
    override internal func performClose(_ sender: Any?) {
        self.onCancel()
    }
}
