import AppKit

/// A note a query found: its title and contexts, and below them the text around the match, with the match in bold.
@MainActor
internal final class QueryResultView: NSTableCellView {
    internal static let height: CGFloat = 46

    internal let contextsLabel = NSTextField(labelWithString: "")
    internal let excerptLabel = NSTextField(labelWithString: "")
    private let note: NoteSummary

    internal init(note: NoteSummary) {
        self.note = note
        super.init(frame: .zero)
        let title = NSTextField(labelWithString: note.title)
        title.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        // The title takes the free width, so the contexts are at the trailing edge.
        title.setContentHuggingPriority(.init(1), for: .horizontal)
        self.textField = title
        self.contextsLabel.stringValue = Self.contexts(of: note)
        self.contextsLabel.font = NSFont.systemFont(ofSize: 11)
        self.excerptLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for label in [title, self.contextsLabel, self.excerptLabel] {
            label.lineBreakMode = .byTruncatingTail
            label.translatesAutoresizingMaskIntoConstraints = false
            self.addSubview(label)
        }
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: self.topAnchor, constant: 6),
            title.leadingAnchor.constraint(equalTo: self.leadingAnchor, constant: 10),
            self.contextsLabel.leadingAnchor.constraint(equalTo: title.trailingAnchor, constant: 8),
            self.contextsLabel.trailingAnchor.constraint(equalTo: self.trailingAnchor, constant: -10),
            self.contextsLabel.firstBaselineAnchor.constraint(equalTo: title.firstBaselineAnchor),
            self.contextsLabel.widthAnchor.constraint(lessThanOrEqualTo: self.widthAnchor, multiplier: 0.4),
            self.excerptLabel.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 2),
            self.excerptLabel.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            self.excerptLabel.trailingAnchor.constraint(lessThanOrEqualTo: self.contextsLabel.trailingAnchor)
        ])
        self.applyColors()
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    /// The selection has a color of its own, on which the text turns white.
    override internal var backgroundStyle: NSView.BackgroundStyle {
        didSet {
            self.applyColors()
        }
    }

    private func applyColors() -> Void {
        let isSelected = self.backgroundStyle == .emphasized
        let color = isSelected == true ? NSColor.alternateSelectedControlTextColor : NSColor.labelColor
        let dimmed = isSelected == true ? NSColor.alternateSelectedControlTextColor.withAlphaComponent(0.8) : NSColor.secondaryLabelColor
        self.textField?.textColor = color
        self.contextsLabel.textColor = dimmed
        self.excerptLabel.attributedStringValue = Self.excerpt(self.note.excerpt, color: dimmed, matchColor: color)
    }

    internal static func contexts(of note: NoteSummary) -> String {
        return note.contexts.map { "\(Mention.Kind.context.rawValue)\(Mention.displayName($0))" }.joined(separator: "  ")
    }

    /// The excerpt in one line, with the matches the index marked in bold and without the marks.
    internal static func excerpt(_ excerpt: String, color: NSColor, matchColor: NSColor) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        let plain: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: color, .paragraphStyle: paragraph]
        let match: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: matchColor, .paragraphStyle: paragraph]
        let result = NSMutableAttributedString()
        for (index, part) in excerpt.replacing(/\s+/, with: " ").components(separatedBy: NoteSummary.matchStart).enumerated() {
            // Everything but the first part starts with a match.
            let pieces = index == 0 ? ["", part] : part.components(separatedBy: NoteSummary.matchEnd)
            result.append(NSAttributedString(string: pieces[0], attributes: match))
            result.append(NSAttributedString(string: pieces.dropFirst().joined(), attributes: plain))
        }
        return result
    }

    /// What VoiceOver says for a note.
    internal static func spoken(_ note: NoteSummary) -> String {
        return [note.title, Self.contexts(of: note), Self.excerpt(note.excerpt, color: .labelColor, matchColor: .labelColor).string].filter { $0.isEmpty == false }.joined(separator: ", ")
    }
}
