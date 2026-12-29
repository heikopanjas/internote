import AppKit

/// The panel above a note's text, in the editor and the capture panel: the title, and those of the note's properties that
/// the settings show here: the contexts and tags below the title, and then the others in one line.
@MainActor
internal final class NoteHeaderView: NSView {
    /// The space below everything.
    private static let bottomPadding: CGFloat = 12

    internal let titleView: NoteTitleView
    internal let mentionBar: MentionBarView
    internal let propertyLine: PropertyLineView
    internal var sharingBadge: SharingBadgeView {
        return self.propertyLine.sharingBadge
    }
    internal var propertiesDisplay = PropertiesDisplay() {
        didSet {
            self.sharingBadge.standard = self.propertiesDisplay.standardSharing
            self.updateMentionBar()
            self.propertyLine.shown = Set(NoteProperty.allCases.filter { $0 != .mentions && self.propertiesDisplay[$0].isInHeader == true })
        }
    }
    /// The paper behind the title.
    internal var tone = PaperTone.white {
        didSet {
            self.needsDisplay = true
        }
    }
    /// The space at both sides, which follows the text's.
    internal var inset: CGFloat {
        didSet {
            self.titleView.inset = self.inset
            self.mentionBar.inset = self.inset
            self.propertyLine.inset = self.inset
        }
    }
    /// The note's contexts and tags, whether they show here or not.
    internal private(set) var mentions: [ShownMention] = []
    private let stack = NSStackView()

    /// `inset` is the space at both sides, so the title and the names start where the text, `body`, does.
    internal init(inset: CGFloat, body: NSTextView) {
        self.inset = inset
        self.titleView = NoteTitleView(inset: inset, body: body)
        self.mentionBar = MentionBarView(inset: inset, bottomPadding: 0)
        self.propertyLine = PropertyLineView(inset: inset)
        super.init(frame: .zero)
        self.stack.setViews([self.titleView, self.mentionBar, self.propertyLine], in: .top)
        self.stack.orientation = .vertical
        self.stack.spacing = 0
        self.stack.edgeInsets.bottom = Self.bottomPadding
        self.stack.translatesAutoresizingMaskIntoConstraints = false
        self.addSubview(self.stack)
        NSLayoutConstraint.activate([
            self.stack.topAnchor.constraint(equalTo: self.topAnchor),
            self.stack.bottomAnchor.constraint(equalTo: self.bottomAnchor),
            self.stack.leadingAnchor.constraint(equalTo: self.leadingAnchor),
            self.stack.trailingAnchor.constraint(equalTo: self.trailingAnchor),
            self.titleView.widthAnchor.constraint(equalTo: self.stack.widthAnchor),
            self.mentionBar.widthAnchor.constraint(equalTo: self.stack.widthAnchor),
            self.propertyLine.widthAnchor.constraint(equalTo: self.stack.widthAnchor)
        ])
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    internal func show(_ mentions: [ShownMention]) -> Void {
        self.mentions = mentions
        self.updateMentionBar()
    }

    private func updateMentionBar() -> Void {
        self.mentionBar.show(self.propertiesDisplay[.mentions].isInHeader == true ? self.mentions : [])
    }

    override internal func draw(_ dirtyRect: NSRect) {
        self.tone.page.setFill()
        self.bounds.fill()
        NSColor.separatorColor.setFill()
        NSRect(x: 0, y: 0, width: self.bounds.width, height: 1).fill()
    }
}
