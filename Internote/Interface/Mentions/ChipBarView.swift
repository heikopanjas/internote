import AppKit

/// Chips in as many rows as they need; hidden without any.
@MainActor
internal class ChipBarView: NSView {
    private static let spacing: CGFloat = 6
    /// Above and below the chips.
    private let padding: CGFloat
    private let bottomPadding: CGFloat

    /// Called with the place of a chip whose button was pressed.
    internal var onRemoveChip: (Int) -> Void = { _ in }
    internal private(set) var chips: [ChipView] = []
    private var shown: [Chip] = []
    /// The space at both sides, so the first chip starts where the text does.
    internal var inset: CGFloat {
        didSet {
            if self.inset != oldValue {
                self.arrange()
            }
        }
    }
    /// The size of the chips' text.
    internal var pointSize = ChipView.standardPointSize {
        didSet {
            if self.pointSize != oldValue {
                self.rebuild()
            }
        }
    }
    private var height: CGFloat = 0

    internal init(inset: CGFloat, padding: CGFloat = 12, bottomPadding: CGFloat = 12) {
        self.inset = inset
        self.padding = padding
        self.bottomPadding = bottomPadding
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

    /// The baseline of the first row, so a label beside the bar lines up with it.
    override internal var firstBaselineOffsetFromTop: CGFloat {
        let font = NSFont.systemFont(ofSize: self.pointSize)
        return self.padding + (ChipView.height(pointSize: self.pointSize) + font.ascender + font.descender) / 2
    }

    internal func show(chips: [Chip]) -> Void {
        if chips != self.shown {
            self.shown = chips
            self.rebuild()
        }
    }

    private func rebuild() -> Void {
        for chip in self.chips {
            chip.removeFromSuperview()
        }
        self.chips = self.shown.enumerated().map { index, chip in
            let view = ChipView(chip: chip, pointSize: self.pointSize)
            view.onRemove = { [weak self] in
                self?.onRemoveChip(index)
            }
            self.addSubview(view)
            return view
        }
        self.isHidden = self.shown.isEmpty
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
        var y = self.padding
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
        self.height = y + rowHeight + self.bottomPadding
        self.invalidateIntrinsicContentSize()
    }
}
