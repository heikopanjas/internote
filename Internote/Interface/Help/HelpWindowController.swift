import AppKit

/// The Help window: the manual, one page at a time and only to read. A page looks like a note, with the same settings, and its links lead to other
/// pages. The window needs no notes folder.
@MainActor
internal final class HelpWindowController: NSObject, NSWindowDelegate, NSTextViewDelegate, NSMenuItemValidation {
    internal static let initialSize = NSSize(width: 760, height: 680)
    internal static let minimumSize = NSSize(width: 480, height: 320)

    internal let window: NSWindow
    internal let titleBar = HelpTitleBarView()
    internal let textView = MarkupTextView(frame: .zero)
    /// The page's title above its text.
    internal let header: NoteHeaderView
    internal private(set) var page: ManualPage?
    /// Whether commands such as Find go to this window; a seam, since tests have no key window.
    internal lazy var isInFront: () -> Bool = { [weak self] in
        return self?.window.isKeyWindow == true
    }
    /// Called with the window's frame, as `frameDescriptor` writes it, whenever it moved or resized.
    internal var onFrameChange: (String) -> Void = { _ in }
    /// Opens links that lead out of the manual.
    internal var onOpenLink: (URL) -> Void = { _ in }

    private let manual: Manual
    private let application: any ApplicationActivating
    private var history = BrowsingHistory<ManualPlace>()
    private var styler: NoteStyler

    internal init(manual: Manual, application: any ApplicationActivating, settings: TypographySettings = .standard) {
        self.manual = manual
        self.application = application
        self.styler = Self.styler(settings)
        self.header = NoteHeaderView(inset: 0, body: self.textView)
        let content = NSViewController()
        content.view = NSView()
        self.window = NSWindow(contentViewController: content)
        super.init()
        self.configureText()
        self.lay(out: content.view)
        for (button, action) in [
            (self.titleBar.contentsButton, #selector(self.showContents(_:))), (self.titleBar.backButton, #selector(self.goBack(_:))),
            (self.titleBar.forwardButton, #selector(self.goForward(_:)))
        ] {
            button.target = self
            button.action = action
        }
        self.window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        HelpTitleBarView.prepare(self.window)
        self.window.isReleasedWhenClosed = false
        self.window.title = String(localized: "Internote Help")
        self.window.setContentSize(Self.initialSize)
        self.window.contentMinSize = Self.minimumSize
        self.window.delegate = self
        self.window.initialFirstResponder = self.textView
        self.window.center()
        self.header.titleView.apply(settings)
        self.updateButtons()
    }

    /// The manual is in English, whatever the system's language is.
    private static func styler(_ settings: TypographySettings) -> NoteStyler {
        return NoteStyler(settings: settings, language: "en")
    }

    private func configureText() -> Void {
        self.textView.delegate = self
        self.textView.isEditable = false
        self.textView.isRichText = false
        self.textView.usesFindBar = true
        self.textView.isIncrementalSearchingEnabled = true
        self.textView.isVerticallyResizable = true
        self.textView.autoresizingMask = [.width]
        // Before the margins, which may stay as they are from then on: a column wider than the window doesn't change them.
        self.textView.onInsetChange = { [weak self] inset in
            self?.header.inset = inset
        }
        self.textView.margins = NSSize(width: 24, height: 16)
        self.textView.setAccessibilityLabel(String(localized: "Page of the manual"))
        self.header.titleView.textView.isEditable = false
        self.header.titleView.textView.allowsUndo = false
        self.header.titleView.placeholder.stringValue = ""
    }

    private func lay(out content: NSView) -> Void {
        let scrollView = NSScrollView()
        scrollView.documentView = self.textView
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .noBorder
        for view in [self.titleBar, self.header, scrollView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
            NSLayoutConstraint.activate([view.leadingAnchor.constraint(equalTo: content.leadingAnchor), view.trailingAnchor.constraint(equalTo: content.trailingAnchor)])
        }
        NSLayoutConstraint.activate([
            self.titleBar.topAnchor.constraint(equalTo: content.topAnchor),
            self.header.topAnchor.constraint(equalTo: self.titleBar.bottomAnchor),
            scrollView.topAnchor.constraint(equalTo: self.header.bottomAnchor),
            scrollView.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])
    }

    // MARK: - Showing

    /// Opens the window on the page it showed last, at first the contents.
    internal func show() -> Void {
        if self.page == nil {
            self.show(Manual.contents)
        }
        self.application.activate()
        self.window.makeKeyAndOrderFront(nil)
        HelpTitleBarView.placeButtons(of: self.window)
    }

    internal func restoreFrame(_ descriptor: String) -> Void {
        self.window.setFrame(from: descriptor)
    }

    /// Goes to another page as a new step. Nothing happens for the page that shows, and for a name without a page.
    internal func open(_ id: String) -> Void {
        let left = self.place
        if id != self.page?.id, self.show(id) == true, let left = left {
            self.history.leave(left)
            self.updateButtons()
        }
    }

    /// Where the user is.
    private var place: ManualPlace? {
        return self.page.map { ManualPlace(id: $0.id, scroll: self.textView.scrollPlace) }
    }

    /// Shows a page from its top, or at a place in it. Returns whether there is one.
    @discardableResult
    private func show(_ id: String, at scroll: ScrollPlace? = nil) -> Bool {
        guard let page = self.manual.page(id) else {
            return false
        }
        self.page = page
        // A title that can't be edited can't be replaced either.
        self.header.titleView.textView.isEditable = true
        self.header.titleView.show(page.title)
        self.header.titleView.textView.isEditable = false
        self.showText(of: page)
        self.textView.setSelectedRange(NSRange(location: 0, length: 0))
        if let scroll = scroll {
            self.textView.scroll(to: scroll)
        }
        else {
            self.textView.scroll(.zero)
        }
        return true
    }

    /// The text is only read, so it goes without its hidden markup, which a search would find, and without the borders of blocks, as on paper.
    private func showText(of page: ManualPage) -> Void {
        let text = NSMutableAttributedString(attributedString: self.styler.styled(page.body))
        text.remove(PrintedNote.unprinted(in: text.string as NSString).union(text.hiddenMarkup))
        self.textView.columnWidth = self.styler.columnWidth
        self.textView.textStorage?.setAttributedString(text)
    }

    /// Follows the Typography settings.
    internal func apply(_ settings: TypographySettings) -> Void {
        self.styler = Self.styler(settings)
        self.header.titleView.apply(settings)
        if let page = self.page {
            self.textView.keepingScrollPosition {
                self.showText(of: page)
            }
        }
    }

    internal func apply(_ paper: PaperSettings) -> Void {
        self.titleBar.tone = paper.titleBar
        self.header.tone = paper.page
        self.textView.tone = paper.page
    }

    // MARK: - Actions

    @objc internal func showContents(_ sender: Any?) -> Void {
        self.open(Manual.contents)
    }

    @objc internal func goBack(_ sender: Any?) -> Void {
        self.go(.back)
    }

    @objc internal func goForward(_ sender: Any?) -> Void {
        self.go(.forward)
    }

    private func go(_ direction: BrowsingHistory<ManualPlace>.Direction) -> Void {
        if let left = self.place, let place = self.history.take(direction) {
            self.history.add(left, direction.opposite)
            self.show(place.id, at: place.scroll)
            self.updateButtons()
        }
    }

    private func updateButtons() -> Void {
        self.titleBar.backButton.isEnabled = self.history.canGo(.back)
        self.titleBar.forwardButton.isEnabled = self.history.canGo(.forward)
    }

    /// Opens the bar that searches the page.
    internal func find() -> Void {
        let item = NSMenuItem()
        item.tag = NSTextFinder.Action.showFindInterface.rawValue
        self.textView.performTextFinderAction(item)
    }

    internal func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
            case #selector(self.goBack(_:)):
                return self.history.canGo(.back)
            case #selector(self.goForward(_:)):
                return self.history.canGo(.forward)
            default:
                return true
        }
    }

    /// Links between pages stay in the window, others open in their default app. A checkbox in an example can't be ticked.
    internal func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        let destination = NoteStyler.destination(of: link)
        if let page = Manual.page(ofLink: destination) {
            self.open(page)
        }
        else if let url = URL(string: destination), ["http", "https"].contains(url.scheme) == true {
            self.onOpenLink(url)
        }
        return true
    }

    // MARK: - The window

    internal func windowDidMove(_ notification: Notification) {
        self.onFrameChange(self.window.frameDescriptor)
    }

    internal func windowDidResize(_ notification: Notification) {
        HelpTitleBarView.placeButtons(of: self.window)
        self.onFrameChange(self.window.frameDescriptor)
    }

    internal func windowDidBecomeKey(_ notification: Notification) {
        HelpTitleBarView.placeButtons(of: self.window)
    }

    internal func windowDidResignKey(_ notification: Notification) {
        HelpTitleBarView.placeButtons(of: self.window)
    }

    internal func windowDidExitFullScreen(_ notification: Notification) {
        HelpTitleBarView.placeButtons(of: self.window)
    }
}
