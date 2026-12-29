import AppKit

/// A heading or an address in the link field: one line with a symbol, headings indented by their level.
@MainActor
internal final class LinkRowView: NSTableCellView {
    internal static let height: CGFloat = 28
    private static let indent: CGFloat = 18

    private let icon = NSImageView()

    internal init(title: String, symbol: String, level: Int = 1) {
        super.init(frame: .zero)
        let label = NSTextField(labelWithString: title)
        label.font = NSFont.systemFont(ofSize: 13, weight: level == 1 ? .medium : .regular)
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        self.textField = label
        self.icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        self.icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 12, weight: .regular)
        for view in [self.icon, label] {
            view.translatesAutoresizingMaskIntoConstraints = false
            self.addSubview(view)
        }
        NSLayoutConstraint.activate([
            self.icon.centerXAnchor.constraint(equalTo: self.leadingAnchor, constant: 18 + CGFloat(level - 1) * Self.indent),
            self.icon.centerYAnchor.constraint(equalTo: self.centerYAnchor),
            label.leadingAnchor.constraint(equalTo: self.icon.centerXAnchor, constant: 14),
            label.trailingAnchor.constraint(lessThanOrEqualTo: self.trailingAnchor, constant: -10),
            label.centerYAnchor.constraint(equalTo: self.centerYAnchor)
        ])
        self.applyColors()
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    override internal var backgroundStyle: NSView.BackgroundStyle {
        didSet {
            self.applyColors()
        }
    }

    private func applyColors() -> Void {
        let isSelected = self.backgroundStyle == .emphasized
        self.textField?.textColor = isSelected == true ? .alternateSelectedControlTextColor : .labelColor
        self.icon.contentTintColor = isSelected == true ? .alternateSelectedControlTextColor : .secondaryLabelColor
    }
}
