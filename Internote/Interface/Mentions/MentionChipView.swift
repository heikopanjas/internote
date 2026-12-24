import AppKit

/// A context or a tag in the panel above a note's text: its symbol, its name, and a button that takes it out of the note.
@MainActor
internal final class MentionChipView: NSView {
    internal static let height: CGFloat = 23

    internal let mention: ShownMention
    internal let label: NSTextField
    internal let removeButton = NSButton()
    internal var onRemove: () -> Void = {}

    internal init(mention: ShownMention) {
        self.mention = mention
        let name = Mention.displayName(mention.mention.name)
        self.label = NSTextField(labelWithString: name)
        super.init(frame: .zero)
        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: mention.mention.kind == .context ? "at" : "number", accessibilityDescription: nil)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 10, weight: .medium)
        icon.contentTintColor = .controlAccentColor
        self.label.font = NSFont.systemFont(ofSize: 12)
        self.label.lineBreakMode = .byTruncatingTail
        self.label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        self.removeButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: String(localized: "Remove \(name)"))
        self.removeButton.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 8, weight: .semibold)
        self.removeButton.contentTintColor = .secondaryLabelColor
        self.removeButton.isBordered = false
        self.removeButton.imagePosition = .imageOnly
        // The text keeps the focus.
        self.removeButton.refusesFirstResponder = true
        self.removeButton.target = self
        self.removeButton.action = #selector(self.remove(_:))
        self.removeButton.isHidden = mention.isRemovable == false
        self.toolTip = mention.isRemovable == true ? nil : String(localized: "Set in the note’s source")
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
            stack.heightAnchor.constraint(equalToConstant: Self.height)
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
