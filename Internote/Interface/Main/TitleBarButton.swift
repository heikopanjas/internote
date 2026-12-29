import AppKit

/// A button in a title bar that is only a symbol, with its label as a tooltip and for assistive apps. The symbol is filled while what the
/// button opens shows.
@MainActor
internal final class TitleBarButton: NSButton {
    internal static let size = NSSize(width: 28, height: 28)

    internal var isFilled = false {
        didSet {
            self.updateImage()
        }
    }
    private let symbol: String

    /// `symbol` is one of the system's or of the asset catalog, which also has to have it with `.fill` if the button is ever filled.
    internal init(symbol: String, label: String) {
        self.symbol = symbol
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        self.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        self.imagePosition = .imageOnly
        self.isBordered = false
        self.contentTintColor = NoteTabBarView.dimmedTextColor
        self.toolTip = label
        self.setAccessibilityLabel(label)
        // With keyboard navigation on, the button would get the focus, and its ring, whenever the focus has nowhere else to go.
        self.refusesFirstResponder = true
        self.updateImage()
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    /// Makes the button call `action` on the press, before the click can close a popup and open it again.
    internal func onPress(_ target: AnyObject, _ action: Selector) -> Void {
        self.target = target
        self.action = action
        self.sendAction(on: .leftMouseDown)
    }

    /// The button that opens a note's properties, in the main window and the New Note panel. Its symbol is Apple's
    /// `interface.window.stack`, which the system only has from macOS 27 on.
    internal static func properties() -> TitleBarButton {
        return TitleBarButton(symbol: "note.properties", label: String(localized: "Properties"))
    }

    private func updateImage() -> Void {
        self.image = NSImage.symbol(self.isFilled == true ? "\(self.symbol).fill" : self.symbol)
    }
}
