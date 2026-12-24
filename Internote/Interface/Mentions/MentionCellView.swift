import AppKit

/// A row's symbol and text; without a symbol it is a hint in gray.
@MainActor
internal final class MentionCellView: NSTableCellView {
    internal init(text: String, symbol: String?) {
        super.init(frame: .zero)
        let label = NSTextField(labelWithString: text)
        label.lineBreakMode = .byTruncatingTail
        label.textColor = symbol == nil ? .secondaryLabelColor : .labelColor
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let icon = NSImageView()
        icon.image = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        icon.contentTintColor = .secondaryLabelColor
        icon.isHidden = symbol == nil
        self.textField = label
        self.imageView = icon
        let stack = NSStackView(views: [icon, label])
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        self.addSubview(stack)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 16),
            stack.leadingAnchor.constraint(equalTo: self.leadingAnchor, constant: 6),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: self.trailingAnchor, constant: -6),
            stack.centerYAnchor.constraint(equalTo: self.centerYAnchor)
        ])
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    /// The symbol turns white with the text on the selection.
    override internal var backgroundStyle: NSView.BackgroundStyle {
        didSet {
            self.imageView?.contentTintColor = self.backgroundStyle == .emphasized ? .alternateSelectedControlTextColor : .secondaryLabelColor
        }
    }
}
