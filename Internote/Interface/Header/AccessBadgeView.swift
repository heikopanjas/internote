import AppKit

/// The lock at the upper right of a note's header, which says whether the note may go to an AI model. A click offers the others.
@MainActor
internal final class AccessBadgeView: NSPopUpButton {
    /// Called with the choice; nil when the note should have no access of its own.
    internal var onChoose: (NoteAccess?) -> Void = { _ in }
    /// What the note itself says.
    internal var own: NoteAccess? {
        didSet {
            self.refresh()
        }
    }
    /// What counts for notes that don't say.
    internal var standard = NoteAccess.protected {
        didSet {
            self.refresh()
        }
    }

    internal init() {
        super.init(frame: NSRect(origin: .zero, size: NoteAccess.badgeSize), pullsDown: false)
        self.isBordered = false
        // The text keeps the focus.
        self.refusesFirstResponder = true
        self.autoenablesItems = false
        for item in NoteAccess.menuItems(target: self, action: #selector(self.choose(_:))) {
            self.menu?.addItem(item)
        }
        self.setAccessibilityLabel(String(localized: "Access"))
        self.refresh()
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    override internal var intrinsicContentSize: NSSize {
        return NoteAccess.badgeSize
    }

    override internal var alignmentRectInsets: NSEdgeInsets {
        return NSEdgeInsetsZero
    }

    private func refresh() -> Void {
        self.select(self.itemArray.first { $0.isSeparatorItem == false && $0.access == self.own })
        let name = (self.own ?? self.standard).displayName
        let description = self.own == nil ? String(localized: "\(name) by default") : name
        self.toolTip = String(localized: "Access for AI models: \(description)")
        self.setAccessibilityValue(description)
        self.needsDisplay = true
    }

    @objc internal func choose(_ sender: NSMenuItem) -> Void {
        // The button selected the item, but the note may refuse the change.
        self.refresh()
        self.onChoose(sender.access)
    }

    /// The symbol alone, without the button's title. It is dimmer where the setting decides.
    override internal func draw(_ dirtyRect: NSRect) {
        // An opaque color: the transparency of the label colors would count twice, once in the symbol and once more when it is drawn.
        let look = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium).applying(NSImage.SymbolConfiguration(paletteColors: [.textColor]))
        let strength = self.own == nil ? 0.45 : 0.85
        if let symbol = (self.own ?? self.standard).symbol?.withSymbolConfiguration(look) {
            let origin = NSPoint(x: self.bounds.midX - symbol.size.width / 2, y: self.bounds.midY - symbol.size.height / 2)
            symbol.draw(in: NSRect(origin: origin, size: symbol.size), from: .zero, operation: .sourceOver, fraction: strength, respectFlipped: true, hints: nil)
        }
    }
}
