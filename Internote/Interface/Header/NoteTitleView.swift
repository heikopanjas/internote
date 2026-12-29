import AppKit

/// A note's title above its text, edited in place, in as many lines as it needs.
///
/// Return, Tab, and the down arrow at its end go on in the text; Shift-Tab, and the up arrow at the text's start, come back.
/// `@` and `#` work as in the text. Pasting several lines puts the first into the title and the others into the text.
@MainActor
internal final class NoteTitleView: NSView, NSTextViewDelegate {
    private static let topPadding: CGFloat = 14
    /// The title's size in the size of a first-level heading.
    private static let scale: CGFloat = 1.2

    internal let textView = NoteTextView(frame: .zero)
    internal let mentionPicker: MentionPicker
    internal let placeholder = NSTextField(labelWithString: String(localized: "Title"))
    /// Called with every change the user makes, undoing included.
    internal var onChange: (String) -> Void = { _ in }
    /// Called for Escape; returns whether that was handled.
    internal var onCancel: () -> Bool = { false }
    /// The undo history the title shares with the text; nil for the window's.
    internal var sharedUndoManager: () -> UndoManager? = { nil }
    /// The text below the title.
    private weak var body: NSTextView?
    /// The space at both sides, so the title starts where the text does.
    internal var inset: CGFloat {
        didSet {
            if self.inset != oldValue {
                self.arrange()
            }
        }
    }
    /// The least space at the right side, for what is shown there.
    internal var leastTrailingInset: CGFloat = 0 {
        didSet {
            if self.leastTrailingInset != oldValue {
                self.arrange()
            }
        }
    }
    private var textHeight: CGFloat = 0
    /// The look of the whole title.
    private var attributes: [NSAttributedString.Key: Any] = [.foregroundColor: NSColor.labelColor]
    /// Set while the title follows the note, so the change isn't sent back.
    private var isFollowing = false

    internal init(inset: CGFloat, body: NSTextView) {
        self.inset = inset
        self.body = body
        self.mentionPicker = MentionPicker(textView: self.textView)
        super.init(frame: .zero)
        self.textView.delegate = self
        self.textView.isRichText = false
        self.textView.allowsUndo = true
        self.textView.importsGraphics = false
        self.textView.takesFormats = false
        self.textView.drawsBackground = false
        self.textView.isAutomaticQuoteSubstitutionEnabled = false
        self.textView.isAutomaticDashSubstitutionEnabled = false
        self.textView.isAutomaticTextReplacementEnabled = false
        self.textView.isAutomaticSpellingCorrectionEnabled = false
        self.textView.textContainerInset = .zero
        self.textView.textContainer?.lineFragmentPadding = 0
        self.textView.setAccessibilityLabel(self.placeholder.stringValue)
        self.placeholder.textColor = .tertiaryLabelColor
        self.placeholder.setAccessibilityElement(false)
        // The text view is on top, so a click on the placeholder starts typing.
        self.addSubview(self.placeholder)
        self.addSubview(self.textView)
        self.setContentHuggingPriority(.required, for: .vertical)
        self.setContentCompressionResistancePriority(.required, for: .vertical)
        self.apply(.standard)
        for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(self.didUndo(_:)), name: name, object: nil)
        }
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    /// The title as the note's source holds it.
    internal var title: String {
        return NoteTitle.normalized(self.textView.string)
    }

    internal var isFocused: Bool {
        return self.window != nil && self.window?.firstResponder === self.textView
    }

    /// Shows the note's title, as an edit to undo; a title that differs only in white space, or is being composed, stays. So
    /// does every title during an undo: the note follows the title once that is done.
    internal func show(_ title: String) -> Void {
        guard title != self.title, self.textView.hasMarkedText() == false, self.isUndoing == false else {
            return
        }
        self.isFollowing = true
        self.replace(NSRange(location: 0, length: (self.textView.string as NSString).length), with: title)
        self.isFollowing = false
    }

    private var isUndoing: Bool {
        return self.textView.undoManager.map { $0.isUndoing == true || $0.isRedoing == true } == true
    }

    /// The text view reports no change for an undone or redone one.
    @objc private func didUndo(_ notification: Notification) {
        if let undoManager = self.textView.undoManager, notification.object as? UndoManager === undoManager {
            self.arrange()
            self.onChange(self.title)
        }
    }

    // MARK: - Look

    /// Follows the Typography settings: a first-level heading's font, a bit larger.
    internal func apply(_ settings: TypographySettings) -> Void {
        let heading = NoteStyler(settings: settings).styled("* x").attribute(.font, at: 2, effectiveRange: nil) as? NSFont
        let font = heading.flatMap { NSFont(descriptor: $0.fontDescriptor, size: $0.pointSize * Self.scale) }
        self.attributes[.font] = font
        self.placeholder.font = font
        self.arrange()
    }

    override internal var isFlipped: Bool {
        return true
    }

    override internal var intrinsicContentSize: NSSize {
        return NSSize(width: NSView.noIntrinsicMetric, height: Self.topPadding + self.textHeight)
    }

    override internal func setFrameSize(_ newSize: NSSize) {
        let isNewWidth = newSize.width != self.frame.width
        super.setFrameSize(newSize)
        if isNewWidth == true {
            self.arrange()
        }
    }

    /// Gives the title its look and the height its lines need. Text put into an empty text view, or brought back by an undo, comes
    /// without the look; a composition keeps its underline.
    private func arrange() -> Void {
        let text = self.textView.string
        self.textView.textStorage?.addAttributes(self.attributes, range: NSRange(location: 0, length: (text as NSString).length))
        self.textView.typingAttributes = self.attributes
        self.placeholder.isHidden = text.isEmpty == false
        // Before the first layout there is no width yet; one line is the best guess.
        let width = self.bounds.width > 0 ? max(self.bounds.width - self.inset - max(self.inset, self.leastTrailingInset), 1) : CGFloat.greatestFiniteMagnitude
        let string = NSAttributedString(string: text.isEmpty == true ? "x" : text, attributes: self.attributes)
        let size = NSSize(width: width, height: .greatestFiniteMagnitude)
        self.textHeight = string.boundingRect(with: size, options: [.usesLineFragmentOrigin, .usesFontLeading]).height.rounded(.up)
        self.textView.frame = NSRect(x: self.inset, y: Self.topPadding, width: min(width, 10_000), height: self.textHeight)
        // A label starts its text 2 points in.
        self.placeholder.sizeToFit()
        self.placeholder.setFrameOrigin(NSPoint(x: self.inset - 2, y: Self.topPadding))
        self.invalidateIntrinsicContentSize()
    }

    // MARK: - Between title and text

    /// Handles a command of the text that leads up to the title. Returns whether the text should ignore it.
    internal func handleInBody(_ command: Selector) -> Bool {
        // The first place that shows, which is after the stars of a heading.
        let start = self.body?.textStorage.map { NSRange(location: HiddenText(text: $0).caret(at: 0), length: 0) }
        // A table there is selected as a whole.
        let isAtStart = self.body?.selectedRange() == start || (self.body as? MarkupTextView)?.selectedTable?.location == 0
        let isUp = command == #selector(NSResponder.moveUp(_:)) && isAtStart == true
        guard isUp == true || command == #selector(NSResponder.insertBacktab(_:)), self.isHiddenOrHasHiddenAncestor == false else {
            return false
        }
        self.window?.makeFirstResponder(self.textView)
        self.textView.setSelectedRange(NSRange(location: (self.textView.string as NSString).length, length: 0))
        return true
    }

    private func goToBody() -> Void {
        self.window?.makeFirstResponder(self.body)
        self.body?.setSelectedRange(NSRange(location: 0, length: 0))
    }

    private func replace(_ range: NSRange, with replacement: String) -> Void {
        if self.textView.shouldChangeText(in: range, replacementString: replacement) == true {
            self.textView.textStorage?.replaceCharacters(in: range, with: replacement)
            self.textView.didChangeText()
        }
    }

    // MARK: - Text view delegate

    /// The title is one line: the first line with text of a longer insertion goes in, and the rest to the start of the text.
    internal func textView(_ textView: NSTextView, shouldChangeTextIn affectedCharRange: NSRange, replacementString: String?) -> Bool {
        guard let text = replacementString, text.contains(where: \.isNewline) == true else {
            return true
        }
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        guard let first = lines.firstIndex(where: { $0.allSatisfy(\.isWhitespace) == false }) else {
            return false
        }
        let title = String(lines[first])
        self.replace(affectedCharRange, with: affectedCharRange.location == 0 ? title.trimmingCharacters(in: .whitespaces) : title)
        let rest = lines[(first + 1)...].joined(separator: "\n").trimmingCharacters(in: .newlines)
        if rest.isEmpty == false, let body = self.body {
            self.goToBody()
            body.insertText(body.string.isEmpty == true ? rest : rest + "\n", replacementRange: NSRange(location: 0, length: 0))
        }
        return false
    }

    internal func textDidChange(_ notification: Notification) {
        self.arrange()
        if self.isFollowing == false, self.textView.hasMarkedText() == false {
            self.onChange(self.title)
            self.mentionPicker.textDidChange()
        }
    }

    internal func textViewDidChangeSelection(_ notification: Notification) {
        self.mentionPicker.follow()
    }

    internal func textDidEndEditing(_ notification: Notification) {
        // The next edit in the shared history belongs to the text.
        self.textView.breakUndoCoalescing()
        self.mentionPicker.leave()
    }

    internal func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if self.mentionPicker.handle(commandSelector) == true {
            return true
        }
        switch commandSelector {
            case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertLineBreak(_:)), #selector(NSResponder.insertTab(_:)):
                self.goToBody()
                return true
            case #selector(NSResponder.moveDown(_:)) where textView.selectedRange() == NSRange(location: (textView.string as NSString).length, length: 0):
                self.goToBody()
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                return self.onCancel()
            default:
                return false
        }
    }

    internal func undoManager(for view: NSTextView) -> UndoManager? {
        return self.sharedUndoManager()
    }
}
