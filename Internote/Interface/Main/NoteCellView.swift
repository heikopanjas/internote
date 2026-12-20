import AppKit

/// A note row: the title in the reading font, the excerpt, and a line of details.
@MainActor
internal final class NoteCellView: NSTableCellView {
    internal let titleLabel: NSTextField
    internal let excerptLabel: NSTextField
    internal let detailsLabel: NSTextField

    internal init(note: NoteSummary, now: Date) {
        let excerptFont = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        self.titleLabel = NSTextField(labelWithString: note.title)
        self.excerptLabel = NSTextField(labelWithAttributedString: NoteRowText.excerpt(note.excerpt, font: excerptFont))
        self.detailsLabel = NSTextField(labelWithString: NoteRowText.details(of: note, now: now))
        super.init(frame: .zero)
        self.titleLabel.font = ReadingFont.font(size: ReadingFont.titleSize, weight: .medium)
        self.excerptLabel.textColor = .secondaryLabelColor
        self.detailsLabel.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        self.detailsLabel.textColor = .tertiaryLabelColor
        self.textField = self.titleLabel
        let stack = NSStackView(views: [self.titleLabel, self.excerptLabel, self.detailsLabel])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        for label in [self.titleLabel, self.excerptLabel, self.detailsLabel] {
            label.lineBreakMode = .byTruncatingTail
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        self.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: self.leadingAnchor, constant: 4),
            stack.trailingAnchor.constraint(equalTo: self.trailingAnchor, constant: -4),
            stack.centerYAnchor.constraint(equalTo: self.centerYAnchor)
        ])
    }

    internal required init?(coder: NSCoder) {
        return nil
    }
}
