import AppKit

/// Runs the capture panel: the note's title and text. As in the editor, the title has a place of its own above the text, and `@`
/// offers contexts and `#` tags, which go below the title.
///
/// The text looks like a note in the editor, with the Typography settings, or, after ⌘., like a note's source, with the Source
/// settings. Escape hides the panel and keeps the draft for the next open; a save clears it.
@MainActor
internal final class CaptureController: NSObject, NSTextViewDelegate {
    private static let margin: CGFloat = 12
    /// The space above and below a row of text around the draft.
    private static let rowPadding: CGFloat = 10

    internal let panel = CapturePanel()
    internal let textView = MarkupTextView(frame: .zero)
    /// Offers contexts and tags after `@` and `#`; off while the source shows.
    internal let mentionPicker: MentionPicker
    /// The draft's title, contexts, and tags above the text.
    internal let header: NoteHeaderView
    /// The names both pickers offer, the text's and the title's.
    internal var suggestions: () async -> MentionSuggestions = { MentionSuggestions() } {
        didSet {
            self.mentionPicker.suggestions = self.suggestions
            self.titleView.mentionPicker.suggestions = self.suggestions
        }
    }
    internal var titleView: NoteTitleView {
        return self.header.titleView
    }
    internal var mentionBar: MentionBarView {
        return self.header.mentionBar
    }
    internal private(set) var mentions: [Mention] = [] {
        didSet {
            self.onDraftChange()
        }
    }
    /// The draft's own sharing; without one the setting counts.
    internal private(set) var sharing: NoteSharing? {
        didSet {
            self.onDraftChange()
            self.header.sharingBadge.own = self.sharing
            self.panel.sharing = self.sharing
            self.properties.reload()
        }
    }
    /// The draft's properties. They hang from a floating panel, so the app the user is in stays active.
    internal let properties = PropertiesController(isFloating: true)
    /// Links from the draft, whose paths start at the notes folder, where the note will be.
    internal let link = LinkController(isFloating: true)
    internal let popups: PopupSwitcher
    internal let statusLabel = NSTextField(labelWithString: "")
    /// The keyboard shortcuts, above or below the text, or not shown.
    internal let hintLabel = NSTextField(labelWithString: String(localized: "⌘↩ Save   ⇧⌘L Checklist   ⌘L Link   ⌘. Source   @ Context   # Tag   Esc Close"))
    /// Writes the draft; returns whether the note is on disk.
    internal var onSave: (CaptureDraft) async -> Bool = { _ in false }
    /// Called right after a save, whether it worked or not, once the panel holds what is left to keep.
    internal var onSaveEnd: () async -> Void = {}
    /// Opens a link's destination.
    internal var onOpenLink: (String) -> Void = { _ in }
    /// Called with every change of the draft.
    internal var onDraftChange: () -> Void = {}
    internal private(set) var saveTask: Task<Void, Never>?

    private let screens: any ScreenLocating
    private let stack = NSStackView()
    private let hintRow = NSStackView()
    private let statusRow = NSStackView()
    /// While a draft is saved it can't be edited, so what the save clears is what it wrote.
    private var isSaving = false {
        didSet {
            self.updateEditing()
        }
    }
    /// Whether the panel stays closed and its draft as it is, while the app quits.
    internal var isFrozen = false {
        didSet {
            self.updateEditing()
        }
    }
    private var canEdit: Bool {
        return self.isSaving == false && self.isFrozen == false
    }
    /// Whether the last save failed.
    private var hasFailed = false
    /// Whether the panel was opened again while the draft was saved; it then stays for the next note.
    private var isReopened = false
    private var styler: NoteStyler
    private var sourceSettings = SourceSettings(fontFamily: SourceSettings.systemMono)

    internal init(screens: any ScreenLocating, settings: TypographySettings = .standard) {
        self.screens = screens
        self.styler = NoteStyler(settings: settings)
        self.mentionPicker = MentionPicker(textView: self.textView)
        self.header = NoteHeaderView(inset: 0, body: self.textView)
        self.popups = PopupSwitcher(popups: [self.properties, self.link])
        super.init()
        self.configure()
        self.restyle()
        self.titleView.apply(settings)
        self.titleView.onChange = { [weak self] _ in
            self?.onDraftChange()
        }
        self.titleView.onCancel = { [weak self] in
            self?.cancel()
            return true
        }
        for picker in [self.mentionPicker, self.titleView.mentionPicker] {
            picker.isEnabled = { [weak self] in
                return self?.panel.isShowingSource == false
            }
            picker.onTake = { [weak self] mention in
                self?.set(mention, isOn: true)
            }
        }
        self.mentionBar.onRemove = { [weak self] mention in
            self?.set(mention, isOn: false)
        }
        self.panel.onSetSharing = { [weak self] sharing in
            self?.set(sharing: sharing)
        }
        self.connectProperties()
        self.panel.onSave = { [weak self] in
            self?.save()
        }
        self.panel.onCancel = { [weak self] in
            self?.cancel()
        }
        self.panel.onToggleList = { [weak self] kind in
            self?.toggleList(kind)
        }
        self.panel.onInsertLink = { [weak self] in
            self?.panel.makeFirstResponder(self?.textView)
            self?.textView.insertLink(nil)
        }
        self.textView.onInsertLink = { [weak self] in
            self?.toggleLink()
        }
        self.panel.onToggleSource = { [weak self] in
            self?.toggleSource()
        }
    }

    private func connectProperties() -> Void {
        let properties = { [weak self] () -> NoteProperties? in
            return self.map { controller in
                return NoteProperties(
                    file: nil, sharing: controller.sharing, mentions: controller.header.mentions, isEditable: controller.canEdit, created: nil,
                    text: controller.styler.snapshot(of: controller.textView.string).content.plainText)
            }
        }
        self.properties.properties = properties
        self.header.propertyLine.note = properties
        self.properties.onSetSharing = { [weak self] sharing in
            self?.set(sharing: sharing)
        }
        self.properties.onRemoveMention = { [weak self] mention in
            self?.set(mention, isOn: false)
        }
        self.header.sharingBadge.onChoose = { [weak self] sharing in
            self?.set(sharing: sharing)
        }
        self.properties.onVisibilityChange = { [weak self] isVisible in
            self?.panel.titleBar.propertiesButton.isFilled = isVisible
        }
        self.panel.titleBar.propertiesButton.onPress(self, #selector(self.clickedPropertiesButton(_:)))
        self.panel.onToggleProperties = { [weak self] in
            self?.toggleProperties()
        }
        self.panel.onBecomeKey = { [weak self] in
            self?.popups.windowDidBecomeKey()
        }
    }

    private func toggleProperties() -> Void {
        self.popups.toggle(self.properties) {
            self.properties.show(over: self.panel, under: self.panel.titleBar.propertiesButton)
        }
    }

    private func toggleLink() -> Void {
        self.popups.toggle(self.link) {
            self.link.show(over: self.panel) { [weak self] in
                return self?.textView.caretOnScreen
            }
        }
    }

    @objc internal func clickedPropertiesButton(_ sender: Any?) -> Void {
        self.popups.clicked(self.properties, toggle: self.toggleProperties)
    }

    /// The panel's current content.
    internal var draft: CaptureDraft {
        return CaptureDraft(title: self.titleView.title, text: self.textView.string, mentions: self.mentions, sharing: self.sharing)
    }

    /// Where the panel opens: centered on the visible frame, as large as `CapturePanel.size` allows.
    internal static func frame(in visibleFrame: NSRect) -> NSRect {
        let width = min(CapturePanel.size.width, visibleFrame.width)
        let height = min(CapturePanel.size.height, visibleFrame.height)
        return NSRect(x: visibleFrame.midX - width / 2, y: visibleFrame.midY - height / 2, width: width, height: height).integral
    }

    // MARK: - Showing

    /// Opens the panel on the screen under the pointer with the draft as it was left, without activating the app. A new draft
    /// starts with its title.
    internal func show() -> Void {
        guard self.isFrozen == false else {
            return
        }
        self.showStatus("")
        self.isReopened = true
        if let visibleFrame = self.screens.visibleFrameUnderPointer() {
            self.panel.setFrame(Self.frame(in: visibleFrame), display: false)
        }
        self.panel.orderFrontRegardless()
        self.panel.makeKey()
        CaptureTitleBarView.placeButtons(of: self.panel)
        if self.panel.firstResponder !== self.textView {
            self.panel.makeFirstResponder(self.titleView.textView)
        }
    }

    // MARK: - Commands

    /// Writes the draft as a new note, then clears and hides the panel. An empty draft, or one already being saved, is left
    /// alone; a failed save keeps the panel open with a message.
    internal func save() -> Void {
        self.finishMentions()
        let draft = self.draft
        guard draft.isEmpty == false, self.canEdit == true else {
            return
        }
        self.isSaving = true
        self.isReopened = false
        self.saveTask = Task {
            let saved = await self.onSave(draft)
            self.isSaving = false
            self.hasFailed = saved == false
            if saved == false {
                self.showStatus(String(localized: "Internote couldn't save this note."))
            }
            else if self.draft != draft {
                // Such as an undo, which works without the text views. Nothing that isn't on disk goes away.
                self.showStatus(String(localized: "This note was saved without the latest changes."))
            }
            else {
                self.clear()
            }
            await self.onSaveEnd()
        }
    }

    /// Waits for a save that is running. Returns false when it failed: the draft is then nowhere but in the panel, which opens again.
    internal func finishSaving() async -> Bool {
        guard self.isSaving == true else {
            return true
        }
        await self.saveTask?.value
        if self.hasFailed == true {
            self.panel.orderFrontRegardless()
            self.panel.makeKey()
        }
        return self.hasFailed == false
    }

    /// Shows another draft, as one that nothing was changed in yet.
    internal func show(_ draft: CaptureDraft) -> Void {
        self.titleView.show(draft.title)
        self.textView.string = draft.body
        self.mentions = draft.mentions
        self.sharing = draft.sharing
        self.showMentions()
        self.header.propertyLine.noteChanged(nil)
        self.textView.undoManager?.removeAllActions()
        self.restyle()
    }

    /// Starts a new draft, and hides the panel unless it was opened for one meanwhile.
    private func clear() -> Void {
        self.panel.isShowingSource = false
        self.show(CaptureDraft())
        self.panel.makeFirstResponder(self.titleView.textView)
        if self.isReopened == false {
            self.hide()
        }
    }

    private func hide() -> Void {
        self.popups.close()
        self.panel.orderOut(nil)
    }

    private func updateEditing() -> Void {
        self.textView.isEditable = self.canEdit
        self.titleView.textView.isEditable = self.canEdit
        self.properties.reload()
    }

    /// Hides the panel and keeps the draft.
    internal func cancel() -> Void {
        self.finishMentions()
        self.hide()
    }

    /// Takes names that are still being typed out of the text and the title.
    private func finishMentions() -> Void {
        self.mentionPicker.finish()
        self.titleView.mentionPicker.finish()
    }

    /// Turns the selected lines of the text into list items or checkboxes, or back into text, also while the title has the focus.
    internal func toggleList(_ kind: ListItemEdit.Kind) -> Void {
        self.panel.makeFirstResponder(self.textView)
        self.textView.makeLines(kind)
    }

    /// Switches between the text as a note and as its source. A draft has no header yet, so only the look changes; the text,
    /// the caret, and the undo history stay.
    internal func toggleSource() -> Void {
        self.finishMentions()
        self.panel.isShowingSource.toggle()
        self.restyle()
        self.updateTypingAttributes()
    }

    /// Adds a context or a tag to the draft, or takes it out, as a change to undo.
    internal func set(_ mention: Mention, isOn: Bool) -> Void {
        guard self.canEdit == true, self.mentions.contains(where: mention.isSame) != isOn else {
            return
        }
        self.mentions = isOn == true ? self.mentions + [mention] : self.mentions.filter { $0.isSame(as: mention) == false }
        self.showMentions()
        self.textView.undoManager?.registerUndo(withTarget: self) { controller in
            controller.set(mention, isOn: isOn == false)
        }
    }

    private func showMentions() -> Void {
        self.header.show(ShownMention.unique(self.mentions.map { ShownMention(mention: $0, isRemovable: true) }))
    }

    /// Gives the draft this sharing, or none of its own for nil, as a change to undo.
    internal func set(sharing: NoteSharing?) -> Void {
        let earlier = self.sharing
        guard self.canEdit == true, sharing != earlier else {
            return
        }
        self.textView.breakUndoCoalescing()
        self.sharing = sharing
        self.textView.undoManager?.registerUndo(withTarget: self) { controller in
            controller.set(sharing: earlier)
        }
    }

    private func replace(_ range: NSRange, with replacement: String) -> Void {
        if self.textView.shouldChangeText(in: range, replacementString: replacement) == true {
            self.textView.replaceCharacters(in: range, with: replacement)
            self.textView.didChangeText()
        }
    }

    // MARK: - Look

    /// Follows the Typography settings.
    internal func apply(_ settings: TypographySettings) -> Void {
        self.styler = NoteStyler(settings: settings)
        self.titleView.apply(settings)
        self.restyle()
        self.updateTypingAttributes()
    }

    /// Puts the draft on the paper of notes; the title bar and the rows around the text have the main window's title bar tone.
    internal func apply(_ paper: PaperSettings) -> Void {
        self.header.tone = paper.page
        self.textView.tone = paper.page
        self.panel.titleBar.tone = paper.titleBar
        self.panel.backgroundColor = paper.titleBar.titleBar
    }

    /// Follows the Source settings.
    internal func apply(source settings: SourceSettings) -> Void {
        self.sourceSettings = settings
        self.restyle()
        self.updateTypingAttributes()
    }

    /// Styles the whole draft as the editor would. A composition, such as a dead key's, is left alone until it ends.
    private func restyle() -> Void {
        guard let storage = self.textView.textStorage, self.textView.hasMarkedText() == false else {
            return
        }
        self.textView.columnWidth = self.panel.isShowingSource == true ? nil : self.styler.columnWidth
        if self.panel.isShowingSource == true {
            self.sourceSettings.style(storage, in: NSRange(location: 0, length: storage.length))
        }
        else {
            self.styler.style(storage)
        }
        if storage.length == 0 {
            self.updateTypingAttributes()
        }
    }

    /// Gives the caret and what is typed next the look of the text.
    private func updateTypingAttributes() -> Void {
        self.textView.typingAttributes = self.panel.isShowingSource == true ? self.sourceSettings.attributes : self.styler.paragraphAttributes
    }

    // MARK: - Delegates

    internal func textDidChange(_ notification: Notification) {
        self.restyle()
        self.onDraftChange()
        self.mentionPicker.textDidChange()
        self.header.propertyLine.noteChanged(nil)
    }

    internal func textViewDidChangeSelection(_ notification: Notification) {
        self.mentionPicker.follow()
    }

    internal func textDidEndEditing(_ notification: Notification) {
        // The next edit in the shared history may be the title's.
        self.textView.breakUndoCoalescing()
        self.mentionPicker.leave()
    }

    /// A checkbox's link ticks or unticks it in the draft; every other link opens through the owner.
    internal func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        let destination = NoteStyler.destination(of: link)
        if destination == NoteStyler.checkboxLink, let storage = textView.textStorage {
            var box = NSRange()
            storage.attribute(.link, at: charIndex, longestEffectiveRange: &box, in: NSRange(location: 0, length: storage.length))
            let selection = textView.selectedRange()
            self.replace(box, with: storage.mutableString.substring(with: box) == "[ ]" ? "[X]" : "[ ]")
            textView.setSelectedRange(selection)
        }
        else {
            self.onOpenLink(destination)
        }
        return true
    }

    /// The picker takes its commands first; then Escape cancels instead of completing words.
    internal func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if self.mentionPicker.handle(commandSelector) == true || self.titleView.handleInBody(commandSelector) == true {
            return true
        }
        guard commandSelector == #selector(NSResponder.cancelOperation(_:)) else {
            return false
        }
        self.cancel()
        return true
    }

    // MARK: - Layout

    private func configure() -> Void {
        self.textView.isRichText = false
        self.textView.allowsUndo = true
        self.textView.isAutomaticQuoteSubstitutionEnabled = false
        self.textView.isAutomaticDashSubstitutionEnabled = false
        self.textView.onInsetChange = { [weak self] inset in
            self?.header.inset = inset
        }
        self.textView.margins = NSSize(width: 8, height: 8)
        self.textView.isVerticallyResizable = true
        self.textView.autoresizingMask = [.width]
        self.textView.delegate = self
        let scrollView = NSScrollView()
        scrollView.documentView = self.textView
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .noBorder
        self.statusLabel.textColor = .systemRed
        self.hintLabel.textColor = .secondaryLabelColor
        for (row, label) in [(self.statusRow, self.statusLabel), (self.hintRow, self.hintLabel)] {
            label.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
            row.addArrangedSubview(label)
            row.edgeInsets = NSEdgeInsets(top: Self.rowPadding, left: Self.margin, bottom: Self.rowPadding, right: Self.margin)
        }
        self.stack.setViews([self.header, scrollView, self.statusRow], in: .leading)
        self.stack.orientation = .vertical
        self.stack.alignment = .leading
        self.stack.spacing = 0
        self.stack.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        let titleBar = self.panel.titleBar
        titleBar.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(self.stack)
        content.addSubview(titleBar)
        NSLayoutConstraint.activate([
            titleBar.topAnchor.constraint(equalTo: content.topAnchor),
            titleBar.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            titleBar.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            self.stack.topAnchor.constraint(equalTo: titleBar.bottomAnchor),
            self.stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            self.stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            self.stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            self.header.widthAnchor.constraint(equalTo: self.stack.widthAnchor),
            scrollView.widthAnchor.constraint(equalTo: self.stack.widthAnchor)
        ])
        self.panel.contentView = content
        self.showStatus("")
        self.show(hints: .bottom)
    }

    /// Puts the keyboard shortcuts above or below the text, or takes them away; the text gets the room.
    internal func show(hints: CaptureHints) -> Void {
        self.hintRow.removeFromSuperview()
        switch hints {
            case .hide:
                break
            case .top:
                self.stack.insertArrangedSubview(self.hintRow, at: 0)
            case .bottom:
                self.stack.addArrangedSubview(self.hintRow)
        }
    }

    /// Shows a message in a row of its own under the text, or no row for an empty one.
    private func showStatus(_ message: String) -> Void {
        self.statusLabel.stringValue = message
        self.statusRow.isHidden = message.isEmpty
    }
}
