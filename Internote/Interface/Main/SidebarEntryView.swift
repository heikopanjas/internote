import AppKit

/// A sidebar row as Mail draws its mailboxes: an outline symbol in the accent color, the title, and for entries a gray
/// badge with the count, hidden at zero.
@MainActor
internal final class SidebarEntryView: NSTableCellView {
    internal let countLabel: NSTextField
    internal let badge = SidebarBadgeView()

    internal init(title: String, symbol: String, count: Int?) {
        self.countLabel = NSTextField(labelWithString: count?.formatted() ?? "")
        super.init(frame: .zero)
        let image = NSImageView()
        image.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 14, weight: .regular))
        image.contentTintColor = .controlAccentColor
        let label = NSTextField(labelWithString: title)
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        // The title takes the free width, so the badge sits at the trailing edge.
        label.setContentHuggingPriority(.init(1), for: .horizontal)
        self.countLabel.textColor = .secondaryLabelColor
        self.countLabel.font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .medium)
        self.countLabel.alignment = .center
        self.countLabel.translatesAutoresizingMaskIntoConstraints = false
        self.badge.addSubview(self.countLabel)
        self.badge.isHidden = (count ?? 0) == 0
        self.imageView = image
        self.textField = label
        let stack = NSStackView(views: [image, label, self.badge])
        stack.orientation = .horizontal
        stack.distribution = .fill
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        self.addSubview(stack)
        NSLayoutConstraint.activate([
            image.widthAnchor.constraint(equalToConstant: 20),
            self.countLabel.leadingAnchor.constraint(equalTo: self.badge.leadingAnchor, constant: 6),
            self.countLabel.trailingAnchor.constraint(equalTo: self.badge.trailingAnchor, constant: -6),
            self.countLabel.centerYAnchor.constraint(equalTo: self.badge.centerYAnchor),
            self.badge.heightAnchor.constraint(equalToConstant: 18),
            self.badge.widthAnchor.constraint(greaterThanOrEqualToConstant: 24),
            stack.leadingAnchor.constraint(equalTo: self.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: self.trailingAnchor, constant: -6),
            stack.centerYAnchor.constraint(equalTo: self.centerYAnchor)
        ])
    }

    internal required init?(coder: NSCoder) {
        return nil
    }
}

/// The rounded gray background of a count, redrawn when the appearance changes.
@MainActor
internal final class SidebarBadgeView: NSView {
    override internal var wantsUpdateLayer: Bool {
        return true
    }

    override internal func updateLayer() {
        self.layer?.cornerRadius = 9
        self.layer?.backgroundColor = NSColor.quaternaryLabelColor.cgColor
    }
}

/// A sidebar section heading, as Mail's “Favorites”: small, bold, and gray.
@MainActor
internal final class SidebarSectionView: NSTableCellView {
    internal init(title: String) {
        super.init(frame: .zero)
        let label = NSTextField(labelWithString: title)
        label.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
        label.textColor = .tertiaryLabelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        self.textField = label
        self.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: self.leadingAnchor),
            label.trailingAnchor.constraint(lessThanOrEqualTo: self.trailingAnchor),
            label.centerYAnchor.constraint(equalTo: self.centerYAnchor)
        ])
    }

    internal required init?(coder: NSCoder) {
        return nil
    }
}
