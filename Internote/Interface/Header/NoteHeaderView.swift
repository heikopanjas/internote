import AppKit

/// The panel above a note's text, in the editor and the capture panel: the title, below it the contexts and tags, and, if
/// chosen in the settings, the sharing at the upper right.
@MainActor
internal final class NoteHeaderView: NSView {
    /// The space below the title when there are no contexts and tags.
    private static let bottomPadding: CGFloat = 12
    private static let badgeMargin: CGFloat = 12
    /// In the middle of the title's first line at the usual sizes.
    private static let badgeTop: CGFloat = 17

    internal let titleView: NoteTitleView
    internal let mentionBar: MentionBarView
    internal let sharingBadge = SharingBadgeView()
    internal var sharingDisplay = SharingDisplay() {
        didSet {
            self.updateBadge()
        }
    }
    /// The space at both sides, which follows the text's.
    internal var inset: CGFloat {
        didSet {
            self.titleView.inset = self.inset
            self.mentionBar.inset = self.inset
        }
    }
    private let stack = NSStackView()

    /// `inset` is the space at both sides, so the title and the names start where the text, `body`, does.
    internal init(inset: CGFloat, body: NSTextView) {
        self.inset = inset
        self.titleView = NoteTitleView(inset: inset, body: body)
        self.mentionBar = MentionBarView(inset: inset)
        super.init(frame: .zero)
        self.stack.setViews([self.titleView, self.mentionBar], in: .top)
        self.stack.orientation = .vertical
        self.stack.spacing = 0
        self.stack.translatesAutoresizingMaskIntoConstraints = false
        self.sharingBadge.translatesAutoresizingMaskIntoConstraints = false
        self.addSubview(self.stack)
        self.addSubview(self.sharingBadge)
        NSLayoutConstraint.activate([
            self.stack.topAnchor.constraint(equalTo: self.topAnchor),
            self.stack.bottomAnchor.constraint(equalTo: self.bottomAnchor),
            self.stack.leadingAnchor.constraint(equalTo: self.leadingAnchor),
            self.stack.trailingAnchor.constraint(equalTo: self.trailingAnchor),
            self.titleView.widthAnchor.constraint(equalTo: self.stack.widthAnchor),
            self.mentionBar.widthAnchor.constraint(equalTo: self.stack.widthAnchor),
            self.sharingBadge.topAnchor.constraint(equalTo: self.topAnchor, constant: Self.badgeTop),
            self.sharingBadge.trailingAnchor.constraint(equalTo: self.trailingAnchor, constant: -Self.badgeMargin),
            self.sharingBadge.widthAnchor.constraint(equalToConstant: SharingBadgeView.size.width),
            self.sharingBadge.heightAnchor.constraint(equalToConstant: SharingBadgeView.size.height)
        ])
        self.show([])
        self.updateBadge()
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    internal func show(_ mentions: [ShownMention]) -> Void {
        self.mentionBar.show(mentions)
        self.stack.edgeInsets.bottom = mentions.isEmpty == true ? Self.bottomPadding : 0
    }

    /// The title only leaves room for a lock that shows.
    private func updateBadge() -> Void {
        let isShown = self.sharingDisplay.places.contains(.note)
        self.sharingBadge.standard = self.sharingDisplay.standard
        self.sharingBadge.isHidden = isShown == false
        self.titleView.leastTrailingInset = isShown == true ? SharingBadgeView.size.width + 2 * Self.badgeMargin : 0
    }

    override internal func draw(_ dirtyRect: NSRect) {
        NSColor.textBackgroundColor.setFill()
        self.bounds.fill()
        NSColor.separatorColor.setFill()
        NSRect(x: 0, y: 0, width: self.bounds.width, height: 1).fill()
    }
}
