import AppKit

/// The quiet line below a note's title and chips, with the sharing, the dates, the file, and the size of the note, as far as the settings show
/// them there.
///
/// The words are counted off the main actor, and only once nothing changed for a moment, so typing stays as fast as without them.
@MainActor
internal final class PropertyLineView: NSView {
    /// Those that are read from the file or counted.
    private static let loaded: Set<NoteProperty> = [.created, .modified, .size]
    /// With no-break spaces in it and in the properties, a line only breaks between two of them.
    private static let separator = "\u{A0}· "
    private static let topPadding: CGFloat = 8
    /// How far the sharing takes clicks above and below its text.
    private static let clickMargin: CGFloat = 4

    internal let label = NSTextField(wrappingLabelWithString: "")
    /// The first item; the text starts after it.
    internal let sharingBadge = SharingBadgeView()
    /// The note, or nil without one.
    internal var note: () -> NoteProperties? = { nil }
    internal var shown: Set<NoteProperty> = [] {
        didSet {
            if self.shown != oldValue {
                self.load()
            }
        }
    }
    /// The space at both sides, so the line starts where the text does.
    internal var inset: CGFloat {
        didSet {
            if self.inset != oldValue {
                self.arrange()
            }
        }
    }
    /// How long nothing may change before the values are read again.
    internal var updateDelay = Duration.milliseconds(500)
    internal private(set) var loadTask: Task<Void, Never>?
    internal private(set) var waitTask: Task<Void, Never>?
    private var loadCount = 0
    private var url: URL?
    private var values: NotePropertyValues?
    /// Everything but the sharing.
    private var text = ""
    private var height: CGFloat = 0

    internal init(inset: CGFloat) {
        self.inset = inset
        super.init(frame: .zero)
        self.label.isSelectable = false
        self.addSubview(self.label)
        self.addSubview(self.sharingBadge)
        self.sharingBadge.onRefresh = { [weak self] in
            self?.arrange()
        }
        self.isHidden = true
        self.setContentHuggingPriority(.required, for: .vertical)
        self.setContentCompressionResistancePriority(.required, for: .vertical)
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    // MARK: - Values

    /// Follows the note at `url`, or a draft for nil: at once when it is another one, and else after a pause in the changes.
    internal func noteChanged(_ url: URL?) -> Void {
        self.waitTask?.cancel()
        guard url == self.url else {
            self.url = url
            self.values = nil
            self.load()
            return
        }
        guard self.shown.isDisjoint(with: Self.loaded) == false else {
            return
        }
        self.waitTask = Task {
            try? await Task.sleep(for: self.updateDelay)
            if Task.isCancelled == false {
                self.load()
            }
        }
    }

    /// Shows what is known at once, and the rest when it is there, unless a newer load started.
    private func load() -> Void {
        self.loadCount += 1
        let number = self.loadCount
        guard self.shown.isEmpty == false, let note = self.note() else {
            self.isHidden = true
            return
        }
        self.isHidden = false
        self.show(note)
        self.loadTask = Task {
            let values = await NotePropertyValues.load(for: note)
            if number == self.loadCount {
                self.values = values
                self.show(note)
            }
        }
    }

    private func show(_ note: NoteProperties) -> Void {
        let date = { (date: Date) in date.formatted(date: .abbreviated, time: .shortened) }
        let texts: [(property: NoteProperty, text: String?)] = [
            (.created, (note.created ?? self.values?.created).map { String(localized: "Created \(date($0))") }),
            (.modified, (self.values?.modified).map { String(localized: "Modified \(date($0))") }), (.file, note.file?.url.lastPathComponent),
            (.size, self.values?.size.wordsText)
        ]
        self.text = texts.filter { self.shown.contains($0.property) }.compactMap { $0.text?.replacing(" ", with: "\u{A0}") }.joined(separator: Self.separator)
        self.arrange()
    }

    // MARK: - Layout

    override internal var isFlipped: Bool {
        return true
    }

    override internal var intrinsicContentSize: NSSize {
        return NSSize(width: NSView.noIntrinsicMetric, height: self.height)
    }

    override internal func setFrameSize(_ newSize: NSSize) {
        let isNewWidth = newSize.width != self.frame.width
        super.setFrameSize(newSize)
        if isNewWidth == true {
            self.arrange()
        }
    }

    private func arrange() -> Void {
        let hasBadge = self.shown.contains(.sharing)
        let badge = hasBadge == true ? self.sharingBadge.intrinsicContentSize : .zero
        let style = NSMutableParagraphStyle()
        style.firstLineHeadIndent = badge.width
        // A line without a value yet has its height already, so the text below doesn't jump.
        let text = self.text.isEmpty == true ? " " : (hasBadge == true ? Self.separator : "") + self.text
        self.label.attributedStringValue = NSAttributedString(
            string: text, attributes: [.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize), .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: style])
        // Before the first layout there is no width yet; one line is the best guess. A label starts its text 2 points in.
        let width = self.bounds.width > 0 ? max(self.bounds.width - 2 * self.inset, 1) + 4 : 10_000
        let height = self.label.sizeThatFits(NSSize(width: width, height: .greatestFiniteMagnitude)).height.rounded(.up)
        self.label.frame = NSRect(x: self.inset - 2, y: Self.topPadding, width: width, height: height)
        self.sharingBadge.isHidden = hasBadge == false
        self.sharingBadge.frame = NSRect(x: self.inset, y: Self.topPadding, width: badge.width, height: badge.height).insetBy(dx: 0, dy: -Self.clickMargin)
        self.height = Self.topPadding + height
        self.invalidateIntrinsicContentSize()
    }
}
