import AppKit

/// Shows whether a note may leave Internote, and offers the other choices.
@MainActor
internal class SharingPopUpButton: NSPopUpButton {
    /// Called with the choice; nil when the note should not say anything itself.
    internal var onChoose: (NoteSharing?) -> Void = { _ in }
    /// What the note itself says.
    internal var own: NoteSharing? {
        didSet {
            self.refresh()
        }
    }
    /// What counts for notes that don't say.
    internal var standard = NoteSharing.protected {
        didSet {
            self.refresh()
        }
    }

    internal init() {
        super.init(frame: .zero, pullsDown: false)
        self.autoenablesItems = false
        for item in NoteSharing.menuItems(target: self, action: #selector(self.choose(_:))) {
            self.menu?.addItem(item)
        }
        self.setAccessibilityLabel(String(localized: "Sharing"))
        self.refresh()
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    /// Shows what counts now.
    internal func refresh() -> Void {
        self.lastItem?.title = String(localized: "Use Default (\(self.standard.displayName))")
        self.lastItem?.image = self.standard.symbol
        self.select(self.itemArray.first { $0.isSeparatorItem == false && $0.sharing == self.own })
    }

    @objc internal func choose(_ sender: NSMenuItem) -> Void {
        // The button selected the item, but the note may refuse the change.
        self.refresh()
        self.onChoose(sender.sharing)
    }
}
