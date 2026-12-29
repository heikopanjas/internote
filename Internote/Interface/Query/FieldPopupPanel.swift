import AppKit

/// A popup with a field on top, and below it whatever belongs to what is typed there.
@MainActor
internal final class FieldPopupPanel: PopupPanel {
    internal static let width: CGFloat = 840
    internal static let fieldHeight: CGFloat = 40

    internal let field = NSTextField()
    /// The field's own editor, so it can be followed while the user types.
    internal let editor = NSTextView(usingTextLayoutManager: true)

    internal init(title: String, symbol: String, contentHeight: CGFloat, isFloating: Bool = false) {
        super.init(title: title, width: Self.width, headHeight: Self.fieldHeight, contentHeight: contentHeight, isFloating: isFloating)
        self.editor.isFieldEditor = true
        self.editor.isRichText = false
        // A correction would change names and operators.
        self.editor.isAutomaticSpellingCorrectionEnabled = false
        self.editor.isContinuousSpellCheckingEnabled = false
        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        icon.contentTintColor = .secondaryLabelColor
        self.field.font = NSFont.systemFont(ofSize: 14)
        self.field.placeholderString = title
        self.field.isBordered = false
        self.field.drawsBackground = false
        self.field.focusRingType = .none
        self.field.usesSingleLineMode = true
        self.field.cell?.isScrollable = true
        self.field.isAutomaticTextCompletionEnabled = false
        self.field.setAccessibilityLabel(title)
        for view in [icon, self.field] {
            view.translatesAutoresizingMaskIntoConstraints = false
            self.head.addSubview(view)
        }
        NSLayoutConstraint.activate([
            icon.centerXAnchor.constraint(equalTo: self.head.leadingAnchor, constant: 24),
            icon.centerYAnchor.constraint(equalTo: self.field.centerYAnchor),
            self.field.leadingAnchor.constraint(equalTo: self.head.leadingAnchor, constant: 40),
            self.field.trailingAnchor.constraint(equalTo: self.head.trailingAnchor, constant: -16),
            self.field.centerYAnchor.constraint(equalTo: self.head.centerYAnchor)
        ])
    }

    override internal func fieldEditor(_ createFlag: Bool, for object: Any?) -> NSText? {
        return self.editor
    }

    /// Selects the whole text of the field, so typing starts over and an arrow key keeps it.
    override internal func show(over window: NSWindow, under anchor: NSView) -> Void {
        super.show(over: window, under: anchor)
        self.field.selectText(nil)
    }

    override internal func show(over window: NSWindow, at place: @escaping () -> NSRect?, needing height: CGFloat) -> Void {
        super.show(over: window, at: place, needing: height)
        self.field.selectText(nil)
    }
}
