import AppKit

/// A small tag with a symbol, a name, and a button that takes it away: a context or a tag above a note's text, or what goes along with an AI
/// query.
@MainActor
internal final class ChipView: NSView {
    internal static let standardPointSize: CGFloat = 12

    internal static func height(pointSize: CGFloat) -> CGFloat {
        return pointSize + 11
    }

    internal let label: NSTextField
    internal let removeButton = NSButton()
    internal var onRemove: () -> Void = {}

    internal init(chip: Chip, pointSize: CGFloat = ChipView.standardPointSize) {
        let name = chip.name
        self.label = NSTextField(labelWithString: name)
        super.init(frame: .zero)
        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: chip.symbol, accessibilityDescription: nil)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: pointSize - 2, weight: .medium)
        icon.contentTintColor = .controlAccentColor
        self.label.font = NSFont.systemFont(ofSize: pointSize)
        self.label.lineBreakMode = .byTruncatingTail
        self.label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        self.removeButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: String(localized: "Remove \(name)"))
        self.removeButton.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: pointSize - 4, weight: .semibold)
        self.removeButton.contentTintColor = .secondaryLabelColor
        self.removeButton.isBordered = false
        self.removeButton.imagePosition = .imageOnly
        // The text keeps the focus.
        self.removeButton.refusesFirstResponder = true
        self.removeButton.target = self
        self.removeButton.action = #selector(self.remove(_:))
        self.removeButton.isHidden = chip.isRemovable == false
        self.toolTip = chip.toolTip
        let stack = NSStackView(views: [icon, self.label, self.removeButton])
        stack.spacing = 4
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 7, bottom: 0, right: 7)
        stack.translatesAutoresizingMaskIntoConstraints = false
        self.addSubview(stack)
        // The bar sets the chip's frame, which starts out empty and may be too narrow for the content.
        let bottom = stack.bottomAnchor.constraint(equalTo: self.bottomAnchor)
        let trailing = stack.trailingAnchor.constraint(equalTo: self.trailingAnchor)
        bottom.priority = .defaultHigh
        trailing.priority = .defaultHigh
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: self.topAnchor), stack.leadingAnchor.constraint(equalTo: self.leadingAnchor), bottom, trailing,
            stack.heightAnchor.constraint(equalToConstant: Self.height(pointSize: pointSize))
        ])
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    @objc internal func remove(_ sender: Any?) -> Void {
        self.onRemove()
    }

    override internal func draw(_ dirtyRect: NSRect) {
        NSColor.controlAccentColor.withAlphaComponent(0.14).setFill()
        NSBezierPath(roundedRect: self.bounds, xRadius: 6, yRadius: 6).fill()
    }
}
