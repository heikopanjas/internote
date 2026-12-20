import AppKit

/// A sidebar entry: symbol, title, and count.
@MainActor
internal final class SidebarEntryView: NSTableCellView {
    internal let countLabel: NSTextField

    internal init(title: String, symbol: String, count: Int) {
        self.countLabel = NSTextField(labelWithString: count.formatted())
        super.init(frame: .zero)
        let image = NSImageView()
        image.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        let label = NSTextField(labelWithString: title)
        label.lineBreakMode = .byTruncatingTail
        self.countLabel.textColor = .secondaryLabelColor
        self.countLabel.font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        self.imageView = image
        self.textField = label
        let stack = NSStackView(views: [image, label, self.countLabel])
        stack.orientation = .horizontal
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        self.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: self.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: self.trailingAnchor, constant: -4),
            stack.centerYAnchor.constraint(equalTo: self.centerYAnchor)
        ])
    }

    internal required init?(coder: NSCoder) {
        return nil
    }
}
