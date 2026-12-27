import AppKit

/// The popup for AI queries: a message, what goes along with it, and the answer as it arrives.
///
/// Nothing is sent before the popup showed what: Return sends exactly the notes it lists. The answer stays when the popup closes, also while
/// it is still arriving, until the next question.
@MainActor
internal final class AIQueryController: NSObject, NSTextFieldDelegate, NSTextViewDelegate, WindowPopup {
    private enum State: Equatable {
        case idle
        case waiting
        case complete
        case failed(String)
    }

    internal let panel: PopupPanel
    internal let view = AIQueryView(frame: .zero)
    internal let mentionPicker: MentionPicker
    /// What the user works on: the selection or the open note.
    internal var currentSource: () -> AISource? = { nil }
    internal var title: (URL) -> String = { $0.lastPathComponent }
    internal var choice: () -> ModelChoice = { .standard }
    /// Whether the chosen provider has a key.
    internal var hasKey: (ProviderID) -> Bool = { _ in true }
    /// Called instead of opening the popup when it doesn't.
    internal var onMissingKey: () -> Void = {}
    internal var collect: ([AISource]) async -> AIAttachments = { _ in AIAttachments() }
    internal var answer: (AIQuery, @escaping @MainActor @Sendable (String) -> Void) async throws(AIError) -> Void = { _, _ in }
    /// Whether there is a note to insert an answer into.
    internal var canInsert: () -> Bool = { false }
    internal var onInsert: (String) -> Void = { _ in }
    /// Saves an answer as a new note, and returns whether that worked.
    internal var onSave: (String) async -> Bool = { _ in false }
    internal var onOpenLink: (String) -> Void = { _ in }
    internal var onVisibilityChange: (Bool) -> Void = { _ in }
    internal var announce: @MainActor (String) -> Void = NSAccessibility.announce
    internal var pasteboard = NSPasteboard.general
    /// The least time between two updates of the answer: styling it for every word would take longer than the words take to arrive.
    internal var updateDelay = Duration.milliseconds(80)

    internal private(set) var sources: [AISource] = []
    /// What goes along, once it is known and shown.
    internal private(set) var attachments: AIAttachments?
    /// The answer's org source as far as it arrived.
    internal private(set) var text = ""
    internal private(set) var collectTask: Task<Void, Never>?
    internal private(set) var answerTask: Task<Void, Never>?
    internal private(set) var saveTask: Task<Void, Never>?
    private var updateTask: Task<Void, Never>?
    private var collectCount = 0
    private var state = State.idle
    private var shownChoice = ModelChoice.standard
    private var styler = NoteStyler(settings: .standard)

    override internal init() {
        self.panel = PopupPanel(title: String(localized: "AI Query"), symbol: "sparkles", contentHeight: 60)
        self.mentionPicker = MentionPicker(textView: self.panel.editor, use: .attaching)
        super.init()
        self.panel.field.delegate = self
        self.panel.field.placeholderString = String(localized: "Ask about this note, and add others with @ and #")
        self.panel.onClose = { [weak self] in
            self?.stopOrClose()
        }
        self.panel.onCommandReturn = { [weak self] in
            self?.insert(nil)
        }
        self.mentionPicker.onTake = { [weak self] mention in
            self?.add(.mention(mention))
        }
        self.view.chipBar.onRemoveChip = { [weak self] index in
            self?.remove(at: index)
        }
        self.view.answerView.delegate = self
        for (button, action) in [
            (self.view.stopButton, #selector(self.stop(_:))), (self.view.copyButton, #selector(self.copyAnswer(_:))), (self.view.insertButton, #selector(self.insert(_:))),
            (self.view.saveButton, #selector(self.saveAnswer(_:)))
        ] {
            button.target = self
            button.action = action
        }
        self.view.translatesAutoresizingMaskIntoConstraints = false
        self.panel.content.addSubview(self.view)
        NSLayoutConstraint.activate([
            self.view.topAnchor.constraint(equalTo: self.panel.content.topAnchor), self.view.bottomAnchor.constraint(equalTo: self.panel.content.bottomAnchor),
            self.view.leadingAnchor.constraint(equalTo: self.panel.content.leadingAnchor), self.view.trailingAnchor.constraint(equalTo: self.panel.content.trailingAnchor)
        ])
        // A text field has no delegate method for its selection.
        NotificationCenter.default.addObserver(self, selector: #selector(self.selectionDidChange(_:)), name: NSTextView.didChangeSelectionNotification, object: self.panel.editor)
        self.showState()
    }

    /// Shows answers with the Typography settings, like notes.
    internal func apply(_ settings: TypographySettings) -> Void {
        self.styler = NoteStyler(settings: settings)
        self.showAnswer()
    }

    // MARK: - Opening and closing

    internal var isShown: Bool {
        return self.panel.isShown
    }

    /// Opens the popup with what the user works on now, and the contexts and tags added before.
    internal func show(over window: NSWindow, under anchor: NSView) -> Void {
        self.shownChoice = self.choice()
        guard self.hasKey(self.shownChoice.provider) == true else {
            self.onMissingKey()
            return
        }
        let mentions = self.sources.filter { source in
            if case .mention = source {
                return true
            }
            return false
        }
        self.sources = [self.currentSource()].compactMap(\.self) + mentions
        self.panel.show(over: window, under: anchor)
        self.sourcesChanged()
        self.showState()
        self.onVisibilityChange(true)
    }

    internal func close() -> Void {
        guard self.isShown == true else {
            return
        }
        self.mentionPicker.close()
        self.panel.dismiss()
        self.onVisibilityChange(false)
    }

    /// Escape stops an answer before it closes the popup.
    private func stopOrClose() -> Void {
        if self.state == .waiting {
            self.stop(nil)
        }
        else {
            self.close()
        }
    }

    // MARK: - Attachments

    private func add(_ source: AISource) -> Void {
        if self.sources.contains(source) == false {
            self.sources.append(source)
        }
        self.sourcesChanged()
    }

    private func remove(at index: Int) -> Void {
        self.sources.remove(at: index)
        self.sourcesChanged()
    }

    /// Finds the notes for what is attached now. Until they are known and shown, nothing can be sent.
    private func sourcesChanged() -> Void {
        self.view.chipBar.show(chips: self.sources.map(self.chip(for:)))
        self.attachments = nil
        self.showSummary()
        self.collectCount += 1
        let number = self.collectCount
        let sources = self.sources
        self.collectTask = Task {
            let attachments = await self.collect(sources)
            if number == self.collectCount {
                self.attachments = attachments
                self.showSummary()
            }
        }
    }

    private func chip(for source: AISource) -> Chip {
        switch source {
            case .selection(_, let url):
                return Chip(symbol: "text.quote", name: String(localized: "Selection in “\(self.title(url))”"))
            case .note(let url):
                return Chip(symbol: "doc.text", name: self.title(url))
            case .mention(let mention):
                return Chip(symbol: mention.kind.symbolName, name: Mention.displayName(mention.name))
        }
    }

    private func showSummary() -> Void {
        let name = "\(self.shownChoice.provider.displayName), \(self.shownChoice.model)"
        self.view.summaryLabel.stringValue = self.attachments.map { Self.summary(of: $0, for: name) } ?? String(localized: "Gathering the notes…")
        let leftOut = self.attachments?.leftOut ?? []
        self.view.leftOutLabel.isHidden = leftOut.isEmpty
        self.view.leftOutLabel.stringValue = Self.text(for: leftOut)
        self.view.leftOutLabel.toolTip = leftOut.joined(separator: "\n")
        self.updateHeight()
    }

    private static func summary(of attachments: AIAttachments, for name: String) -> String {
        switch attachments.notes.count {
            case 0:
                return String(localized: "Your message goes to \(name), without any note.")
            case 1:
                return String(localized: "Your message goes to \(name), with 1 note of \(attachments.characterCount.formatted()) characters.")
            default:
                return String(localized: "Your message goes to \(name), with \(attachments.notes.count) notes of \(attachments.characterCount.formatted()) characters together.")
        }
    }

    private static func text(for leftOut: [String]) -> String {
        let named = leftOut.prefix(3).map { "“\($0)”" }.joined(separator: ", ")
        let others = leftOut.count - 3
        return others > 0 ? String(localized: "Left out: \(named), and \(others) more.") : String(localized: "Left out: \(named).")
    }

    // MARK: - Message

    internal func controlTextDidChange(_ notification: Notification) {
        self.mentionPicker.textDidChange()
    }

    @objc private func selectionDidChange(_ notification: Notification) {
        self.mentionPicker.follow()
    }

    internal func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard self.mentionPicker.handle(commandSelector) == false else {
            return true
        }
        switch commandSelector {
            case #selector(NSResponder.insertNewline(_:)):
                self.send()
            case #selector(NSResponder.cancelOperation(_:)):
                self.stopOrClose()
            case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.scrollPageDown(_:)):
                self.view.answerView.scrollPageDown(nil)
            case #selector(NSResponder.moveUp(_:)), #selector(NSResponder.scrollPageUp(_:)):
                self.view.answerView.scrollPageUp(nil)
            case #selector(NSResponder.insertTab(_:)), #selector(NSResponder.insertBacktab(_:)):
                // To the answer, to select a part of it.
                self.panel.makeFirstResponder(self.view.hasAnswer == true ? self.view.answerView : self.panel.field)
            default:
                return false
        }
        return true
    }

    private func send() -> Void {
        let message = self.panel.field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard message.isEmpty == false, self.state != .waiting, let attachments = self.attachments else {
            return
        }
        let query = AIQuery(message: message, attachments: attachments.notes, choice: self.shownChoice)
        self.text = ""
        self.state = .waiting
        self.showAnswer()
        self.answerTask = Task {
            do throws(AIError) {
                try await self.answer(query) { [weak self] piece in
                    self?.receive(piece)
                }
                self.finish(.complete)
            }
            catch {
                self.finish(.failed(error.message(for: query.choice.provider)))
            }
        }
        self.panel.field.selectText(nil)
    }

    // MARK: - Answer

    private func receive(_ piece: String) -> Void {
        self.text += piece
        guard self.updateTask == nil else {
            return
        }
        self.updateTask = Task {
            try? await Task.sleep(for: self.updateDelay)
            if Task.isCancelled == false {
                self.updateTask = nil
                self.showAnswer()
            }
        }
    }

    private func finish(_ state: State) -> Void {
        self.updateTask?.cancel()
        self.updateTask = nil
        self.text = self.text.trimmingCharacters(in: .whitespacesAndNewlines)
        self.state = state
        self.showAnswer()
        self.announce(self.view.stateLabel.stringValue)
    }

    /// Shows the answer as far as it arrived. What is there already stays, with the selection and the place in it.
    private func showAnswer() -> Void {
        if let storage = self.view.answerView.textStorage {
            if self.text.hasPrefix(storage.string) == true {
                storage.replaceCharacters(in: NSRange(location: storage.length, length: 0), with: String(self.text.dropFirst(storage.string.count)))
            }
            else {
                storage.setAttributedString(NSAttributedString(string: self.text))
            }
            self.styler.style(storage)
            self.view.answerView.columnWidth = self.styler.columnWidth
        }
        self.showState()
    }

    private func showState() -> Void {
        let isWaiting = self.state == .waiting
        let canUse = isWaiting == false && self.text.isEmpty == false
        self.view.hasAnswer = self.state != .idle
        self.view.answerScroll.isHidden = self.text.isEmpty
        self.view.stopButton.isHidden = isWaiting == false
        for button in [self.view.copyButton, self.view.insertButton, self.view.saveButton] {
            button.isHidden = canUse == false
        }
        self.view.insertButton.isEnabled = self.canInsert()
        self.view.stateLabel.textColor = .secondaryLabelColor
        switch self.state {
            case .idle:
                self.view.stateLabel.stringValue = ""
            case .waiting:
                self.view.stateLabel.stringValue = self.text.isEmpty == true ? String(localized: "Thinking…") : String(localized: "Writing…")
            case .complete:
                self.view.stateLabel.stringValue = String(localized: "The answer is complete.")
            case .failed(let reason):
                self.view.stateLabel.stringValue = reason
                self.view.stateLabel.textColor = .systemRed
        }
        self.view.progress.isHidden = isWaiting == false
        if isWaiting == true {
            self.view.progress.startAnimation(nil)
        }
        else {
            self.view.progress.stopAnimation(nil)
        }
        self.updateHeight()
    }

    private func updateHeight() -> Void {
        self.panel.contentHeight = self.view.measure()
    }

    /// Links in an answer open like those in a note.
    internal func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        let destination = NoteStyler.destination(of: link)
        if destination != NoteStyler.checkboxLink {
            self.onOpenLink(destination)
        }
        return true
    }

    // MARK: - Actions

    /// What arrived until now stays.
    @objc internal func stop(_ sender: Any?) -> Void {
        self.answerTask?.cancel()
    }

    private var canUseAnswer: Bool {
        return self.state != .waiting && self.text.isEmpty == false
    }

    @objc internal func copyAnswer(_ sender: Any?) -> Void {
        if self.canUseAnswer == true {
            self.pasteboard.clearContents()
            self.pasteboard.setString(self.text, forType: .string)
        }
    }

    /// Puts the answer into the note and closes the popup, so the user sees it there.
    @objc internal func insert(_ sender: Any?) -> Void {
        if self.canUseAnswer == true, self.canInsert() == true {
            self.close()
            self.onInsert(self.text)
        }
    }

    @objc internal func saveAnswer(_ sender: Any?) -> Void {
        guard self.canUseAnswer == true else {
            return
        }
        self.saveTask = Task {
            if await self.onSave(self.text) == true {
                self.close()
            }
            else {
                self.finish(.failed(String(localized: "Internote couldn't save the answer as a note.")))
            }
        }
    }
}
