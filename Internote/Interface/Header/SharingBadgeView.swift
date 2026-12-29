import AppKit

/// The first item of the line below a note's title: a lock and a word that say whether the note may leave Internote. A click offers the
/// other choices.
@MainActor
internal final class SharingBadgeView: SharingPopUpButton {
    private static let font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
    /// Between the lock and the word.
    private static let gap: CGFloat = 3
    /// The strength of the text beside it, and the one where the setting decides.
    private static let strength = 0.55
    private static let dimmedStrength = 0.3

    /// Called when it shows something else, which has another width.
    internal var onRefresh: () -> Void = {}

    override internal init() {
        super.init()
        self.isBordered = false
        // The text keeps the focus.
        self.refusesFirstResponder = true
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    private var shown: NoteSharing {
        return self.own ?? self.standard
    }

    // Opaque colors: the transparency of the label colors would count twice, once in the symbol and once more when it is drawn.
    private var lock: NSImage? {
        let look = NSImage.SymbolConfiguration(pointSize: Self.font.pointSize, weight: .regular).applying(NSImage.SymbolConfiguration(paletteColors: [.textColor]))
        return self.shown.symbol?.withSymbolConfiguration(look)
    }

    private var word: NSAttributedString {
        return NSAttributedString(string: self.shown.displayName, attributes: [.font: Self.font, .foregroundColor: NSColor.textColor])
    }

    override internal var intrinsicContentSize: NSSize {
        var size = self.word.size()
        if let lock = self.lock {
            size.width += lock.size.width + Self.gap
        }
        return NSSize(width: size.width.rounded(.up), height: size.height.rounded(.up))
    }

    override internal var alignmentRectInsets: NSEdgeInsets {
        return NSEdgeInsetsZero
    }

    override internal func refresh() -> Void {
        super.refresh()
        let name = self.shown.displayName
        let description = self.own == nil ? String(localized: "\(name) by default") : name
        self.toolTip = String(localized: "Sharing: \(description)")
        self.setAccessibilityValue(description)
        self.needsDisplay = true
        self.onRefresh()
    }

    /// The lock and the word alone, without the look of a button. They are dimmer where the setting decides.
    override internal func draw(_ dirtyRect: NSRect) {
        if let lock = self.lock, let context = NSGraphicsContext.current?.cgContext {
            context.saveGState()
            context.setAlpha(self.own == nil ? Self.dimmedStrength : Self.strength)
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            let origin = NSPoint(x: 0, y: self.bounds.midY - lock.size.height / 2)
            lock.draw(in: NSRect(origin: origin, size: lock.size), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            self.word.draw(at: NSPoint(x: lock.size.width + Self.gap, y: self.bounds.midY - self.word.size().height / 2))
            context.endTransparencyLayer()
            context.restoreGState()
        }
    }
}
