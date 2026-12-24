import AppKit

/// The panel above a note's text with its contexts and tags, in as many rows as they need; hidden without any.
@MainActor
internal final class MentionBarView: NSView {
    private static let spacing: CGFloat = 6
    private static let padding: CGFloat = 12

    /// Called with a context or a tag to take out of the note.
    internal var onRemove: (Mention) -> Void = { _ in }
    internal private(set) var mentions: [ShownMention] = []
    internal private(set) var chips: [MentionChipView] = []
    /// The space at both sides, so the first chip starts where the text does.
    private let inset: CGFloat
    private var height: CGFloat = 0

    internal init(inset: CGFloat) {
        self.inset = inset
        super.init(frame: .zero)
        self.isHidden = true
        self.setContentHuggingPriority(.required, for: .vertical)
        self.setContentCompressionResistancePriority(.required, for: .vertical)
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    override internal var isFlipped: Bool {
        return true
    }

    override internal var intrinsicContentSize: NSSize {
        return NSSize(width: NSView.noIntrinsicMetric, height: self.height)
    }

    internal func show(_ mentions: [ShownMention]) -> Void {
        guard mentions != self.mentions else {
            return
        }
        self.mentions = mentions
        for chip in self.chips {
            chip.removeFromSuperview()
        }
        self.chips = mentions.map { mention in
            let chip = MentionChipView(mention: mention)
            chip.onRemove = { [weak self] in
                self?.onRemove(mention.mention)
            }
            self.addSubview(chip)
            return chip
        }
        self.isHidden = mentions.isEmpty
        self.arrange()
    }

    override internal func setFrameSize(_ newSize: NSSize) {
        let isNewWidth = newSize.width != self.frame.width
        super.setFrameSize(newSize)
        if isNewWidth == true {
            self.arrange()
        }
    }

    /// Puts the chips side by side, and in a new row where one no longer fits.
    private func arrange() -> Void {
        // Before the first layout there is no width yet; one row is the best guess.
        let width = self.bounds.width > 0 ? max(self.bounds.width - 2 * self.inset, 0) : CGFloat.greatestFiniteMagnitude
        var x: CGFloat = 0
        var y = Self.padding
        var rowHeight: CGFloat = 0
        for chip in self.chips {
            let size = chip.fittingSize
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + Self.spacing
            }
            chip.frame = NSRect(x: self.inset + x, y: y, width: min(size.width, width), height: size.height)
            x += size.width + Self.spacing
            rowHeight = size.height
        }
        self.height = y + rowHeight + Self.padding
        self.invalidateIntrinsicContentSize()
        self.needsDisplay = true
    }

    override internal func draw(_ dirtyRect: NSRect) {
        NSColor.textBackgroundColor.setFill()
        self.bounds.fill()
        NSColor.separatorColor.setFill()
        NSRect(x: 0, y: self.bounds.height - 1, width: self.bounds.width, height: 1).fill()
    }
}
