import AppKit

/// The lock at the upper right of a note's header, which says whether the note may leave Internote. A click offers the others.
@MainActor
internal final class SharingBadgeView: SharingPopUpButton {
    /// Room for the widest symbol.
    internal static let size = NSSize(width: 26, height: 22)

    override internal init() {
        super.init()
        self.isBordered = false
        // The text keeps the focus.
        self.refusesFirstResponder = true
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    override internal var intrinsicContentSize: NSSize {
        return Self.size
    }

    override internal var alignmentRectInsets: NSEdgeInsets {
        return NSEdgeInsetsZero
    }

    override internal func refresh() -> Void {
        super.refresh()
        let name = (self.own ?? self.standard).displayName
        let description = self.own == nil ? String(localized: "\(name) by default") : name
        self.toolTip = String(localized: "Sharing: \(description)")
        self.setAccessibilityValue(description)
        self.needsDisplay = true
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
