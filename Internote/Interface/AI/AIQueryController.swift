import AppKit

/// The popup for AI queries: a message, what goes along with it, and the answer as it arrives.
///
/// Nothing is sent before the popup showed what: Return sends exactly the notes it lists. The answer stays when the popup closes, also while
/// it is still arriving, until the next question.
@MainActor
internal final class AIQueryController: NSObject, NSTextFieldDelegate, NSTextViewDelegate, ButtonPopup {
    private enum State: Equatable {
        case idle
        /// Protected notes are among these, and the user is asked before they are sent.
        case confirming([AIAttachment])
        case waiting
        /// The model wants to read this, and the user is asked.
        case asking(LinkRequest)
        case reading(LinkRequest)
        case complete
        case failed(String)

        /// Whether there was a question whose answer isn't there yet.
        var isRunning: Bool {
            switch self {
                case .confirming, .waiting, .asking, .reading:
                    return true
                case .idle, .complete, .failed:
                    return false
            }
        }
    }

    internal let panel: FieldPopupPanel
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
    internal var answer: (AIQuery, AIAnswerHandlers) async throws(AIError) -> Void = { _, _ in }
    /// Whether there is a note to insert an answer into.
    internal var canInsert: () -> Bool = { false }
    internal var onInsert: (String) -> Void = { _ in }
    /// Saves an answer as a new note, and returns whether that worked.
    internal var onSave: (String) async -> Bool = { _ in false }
    /// Called with an answer that couldn't be saved and doesn't show anymore, since another question took its place.
    internal var onUnsaved: (String) -> Void = { _ in }
    internal var onOpenLink: (String) -> Void = { _ in }
    /// The websites that aren't asked about.
    internal var allowedWebsites: () -> [WebDomain] = { [] }
    /// Called when the user allows a website for good.
    internal var onAlwaysAllow: (WebDomain) -> Void = { _ in }
    internal var onVisibilityChange: (Bool) -> Void = { _ in }
    internal var announce: @MainActor (String) -> Void = NSAccessibility.announce
    internal var pasteboard = NSPasteboard.general
    /// The least time between two updates of the answer: styling it for every word would take longer than the words take to arrive.
    internal var updateDelay = Duration.milliseconds(80)

    internal private(set) var sources: [AISource] = []
    /// What goes along, once it is known and shown.
    internal private(set) var attachments: AIAttachments?
    /// Set from the moment something changed until the notes were looked at again. Nothing can be sent or allowed until then: one of them may
    /// be private now.
    private var isOutdated = false
    /// The answer's org source as far as it arrived.
    internal private(set) var text = ""
    internal private(set) var collectTask: Task<Void, Never>?
    internal private(set) var answerTask: Task<Void, Never>?
    internal private(set) var saveTask: Task<Void, Never>?
    /// While an answer is saved, none is saved again.
    private var isSaving = false
    /// Counts the questions that were sent, so the end of a save is told to the answer it belongs to.
    private var answerCount = 0
    /// Counts how often the popup opened. A save closes only the one it was started in.
    private var showCount = 0
    /// What became of the links the model asked for.
    internal private(set) var reports: [LinkReport] = []
    /// Waits for the user's word on a link.
    private var decision: CheckedContinuation<Bool, Never>?
    /// Whether there are links in what goes along; the message can add some.
    private var attachmentsHaveLinks = false
    private var updateTask: Task<Void, Never>?
    internal private(set) var refreshTask: Task<Void, Never>?
    private var collectCount = 0
    private var state = State.idle
    /// What the popup showed before it asked about protected notes.
    private var earlierState = State.idle
    private var shownChoice = ModelChoice.standard
    private var styler = NoteStyler(settings: .standard)

    override internal init() {
        self.panel = FieldPopupPanel(title: String(localized: "AI Query"), symbol: "sparkles", contentHeight: 60)
        self.mentionPicker = MentionPicker(textView: self.panel.editor, use: .attaching)
        super.init()
        self.panel.field.delegate = self
        self.panel.field.placeholderString = String(localized: "Ask about this note, and add others with @ and #")
        self.panel.onClose = { [weak self] in
            self?.stopOrClose()
        }
        self.panel.onCommandReturn = { [weak self] in
            self?.allowOrInsert()
        }
        self.panel.onShiftCommandReturn = { [weak self] in
            self?.alwaysAllow(nil)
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
            (self.view.saveButton, #selector(self.saveAnswer(_:))), (self.view.allowButton, #selector(self.allow(_:))), (self.view.refuseButton, #selector(self.refuse(_:))),
            (self.view.alwaysAllowButton, #selector(self.alwaysAllow(_:)))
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
        self.showCount += 1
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
        if self.state.isRunning == true {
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
        // The question about protected notes was about others.
        self.cancelSending()
        self.view.chipBar.show(chips: self.sources.map(self.chip(for:)))
        self.attachments = nil
        self.showSummary()
        self.gather()
    }

    /// Finds the notes again after some changed on disk or were saved, or after the setting for their sharing or the notes folder changed. From
    /// now on nothing found before counts, also what is still being gathered. Several changes in a row are looked at together.
    internal func notesChanged() -> Void {
        self.isOutdated = true
        self.collectCount += 1
        guard self.isShown == true, self.refreshTask == nil else {
            return
        }
        self.refreshTask = Task {
            try? await Task.sleep(for: self.updateDelay)
            self.refreshTask = nil
            self.gather()
        }
    }

    private func gather() -> Void {
        self.collectCount += 1
        let number = self.collectCount
        let sources = self.sources
        self.collectTask = Task {
            let attachments = await self.collect(sources)
            if number == self.collectCount {
                self.isOutdated = false
                self.show(attachments)
            }
        }
    }

    /// Shows what goes along now. When it is something else, a question about what went along before is taken back.
    private func show(_ attachments: AIAttachments) -> Void {
        if attachments != self.attachments {
            self.cancelSending()
            self.attachments = attachments
            self.attachmentsHaveLinks = LinkScope(message: "", attachments: attachments.notes).isEmpty == false
            self.showSummary()
            self.showLinks()
        }
    }

    /// Looks at the notes once more, right before they are sent: a note can change without anyone having said so yet.
    private func check(_ shown: AIAttachments, for sources: [AISource]) async throws(AIError) -> Void {
        var number: Int
        var current: AIAttachments
        repeat {
            number = self.collectCount
            current = await self.collect(sources)
        } while number != self.collectCount
        guard Task.isCancelled == false else {
            throw .stopped
        }
        guard current == shown else {
            self.notesChanged()
            throw .notesChanged
        }
    }

    private func chip(for source: AISource) -> Chip {
        switch source {
            case .selection(_, _, let url):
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
        self.view.leftOutLabel.stringValue = String(localized: "Left out: \(Self.list(leftOut)).")
        self.view.leftOutLabel.toolTip = leftOut.joined(separator: "\n")
        let withheld = self.attachments?.withheld ?? []
        self.view.withheldLabel.isHidden = withheld.isEmpty
        self.view.withheldLabel.stringValue = String(localized: "Private, not sent: \(Self.list(withheld)).")
        self.view.withheldLabel.toolTip = withheld.joined(separator: "\n")
        let deleted = self.attachments?.deleted ?? []
        self.view.deletedLabel.isHidden = deleted.isEmpty
        self.view.deletedLabel.stringValue = String(localized: "In the Trash, not sent: \(Self.list(deleted)).")
        self.view.deletedLabel.toolTip = deleted.joined(separator: "\n")
        let unsearched = (self.attachments?.unsearched ?? []).map { "\($0.kind.rawValue)\($0.name)" }
        self.view.unsearchedLabel.isHidden = unsearched.isEmpty
        self.view.unsearchedLabel.stringValue = String(
            localized: "Internote couldn't look for the notes of \(unsearched.joined(separator: ", ")). Press Return to try again, or remove them.")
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

    /// The first titles, and how many more there are.
    private static func list(_ titles: [String]) -> String {
        let named = titles.prefix(3).map { "“\($0)”" }.joined(separator: ", ")
        let others = titles.count - 3
        return others > 0 ? String(localized: "\(named), and \(others) more") : named
    }

    // MARK: - Message

    internal func controlTextDidChange(_ notification: Notification) {
        self.mentionPicker.textDidChange()
        self.showLinks()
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

    private var message: String {
        return self.panel.field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Sends the message, after a question when there are protected notes.
    private func send() -> Void {
        guard self.message.isEmpty == false, self.state.isRunning == false, self.isOutdated == false, let attachments = self.attachments else {
            return
        }
        guard attachments.unsearched.isEmpty == true else {
            // Notes the user counts on may be missing, so nothing goes out before they were looked for.
            self.sourcesChanged()
            return
        }
        guard attachments.notes.allSatisfy({ $0.sharing == .public }) == true else {
            self.earlierState = self.state
            self.show(.confirming(attachments.notes))
            self.announce(self.view.questionLabel.stringValue)
            return
        }
        self.send(attachments.notes, of: attachments)
    }

    /// Goes back from the question about protected notes. Nothing was sent.
    private func cancelSending() -> Void {
        if case .confirming = self.state {
            self.show(self.earlierState)
        }
    }

    /// Sends the message with these notes of what the popup shows.
    private func send(_ notes: [AIAttachment], of shown: AIAttachments) -> Void {
        let query = AIQuery(
            message: self.message, attachments: notes, choice: self.shownChoice, canReadLinks: self.canReadLinks(in: LinkScope(message: self.message, attachments: notes)),
            websites: self.allowedWebsites())
        self.answerCount += 1
        self.text = ""
        self.reports = []
        self.state = .waiting
        self.showLinks()
        self.showAnswer()
        let sources = self.sources
        self.answerTask = Task {
            do throws(AIError) {
                try await self.check(shown, for: sources)
                try await self.answer(query, self.handlers)
                self.finish(.complete)
            }
            catch {
                self.finish(.failed(error.message(for: query.choice.provider)))
            }
        }
        self.panel.field.selectText(nil)
    }

    // MARK: - Links

    /// Whether there is any link the model may ask for, or a website where it needs none.
    private func canReadLinks(in scope: LinkScope) -> Bool {
        return scope.isEmpty == false || self.allowedWebsites().isEmpty == false
    }

    private var handlers: AIAnswerHandlers {
        return AIAnswerHandlers(
            onProgress: { progress in
                Self.unlessStopped { self.receive(progress) }
            }, allows: { await self.ask(about: $0) },
            onReading: { request in
                Self.unlessStopped { self.show(.reading(request)) }
            },
            onReport: { report in
                Self.unlessStopped { self.add(report) }
            })
    }

    /// Runs `work` unless the answer whose task this is was stopped. What it still had under way then no longer matters to anyone.
    private static func unlessStopped(_ work: () -> Void) -> Void {
        if Task.isCancelled == false {
            work()
        }
    }

    /// Asks the user about a link and waits for the answer, also while the popup is closed. An answer that was stopped before it came to asking doesn't
    /// ask anymore: nobody would expect the question, and it would wait forever.
    private func ask(about request: LinkRequest) async -> Bool {
        guard Task.isCancelled == false else {
            return false
        }
        self.show(.asking(request))
        self.announce(self.view.questionLabel.stringValue)
        let isAllowed = await withCheckedContinuation { self.decision = $0 }
        Self.unlessStopped { self.show(.waiting) }
        return isAllowed && Task.isCancelled == false
    }

    private func show(_ state: State) -> Void {
        self.state = state
        self.showState()
    }

    private func decide(_ isAllowed: Bool) -> Void {
        self.decision?.resume(returning: isAllowed)
        self.decision = nil
    }

    @objc internal func allow(_ sender: Any?) -> Void {
        self.answerQuestion(true)
    }

    @objc internal func refuse(_ sender: Any?) -> Void {
        self.answerQuestion(false)
    }

    private func answerQuestion(_ isAllowed: Bool) -> Void {
        guard case .confirming(let notes) = self.state else {
            self.decide(isAllowed)
            return
        }
        guard self.isOutdated == false, let attachments = self.attachments else {
            return
        }
        self.cancelSending()
        if self.message.isEmpty == false {
            self.send(isAllowed == true ? notes : notes.filter { $0.sharing == .public }, of: attachments)
        }
    }

    /// Allows this page and from now on every one on its website.
    @objc internal func alwaysAllow(_ sender: Any?) -> Void {
        if self.decision != nil, let website = self.view.website {
            self.onAlwaysAllow(website)
            self.allow(nil)
        }
    }

    private func allowOrInsert() -> Void {
        if self.state.isRunning == true {
            self.allow(nil)
        }
        else {
            self.insert(nil)
        }
    }

    private func add(_ report: LinkReport) -> Void {
        self.reports.append(report)
        self.showLinks()
        self.show(.waiting)
    }

    /// Before a question, that links will be asked about; from the first one on, what became of them.
    private func showLinks() -> Void {
        // The attachments were searched once; they are too long to do it with every letter.
        let hasLinks = self.attachmentsHaveLinks == true || self.canReadLinks(in: LinkScope(message: self.panel.field.stringValue, attachments: []))
        let text = self.reports.isEmpty == false ? Self.text(for: self.reports) : hasLinks == true ? self.linkHint : ""
        if text != self.view.linksLabel.stringValue {
            self.view.linksLabel.stringValue = text
            self.view.linksLabel.toolTip = text
            self.view.linksLabel.isHidden = text.isEmpty
            self.updateHeight()
        }
    }

    private var linkHint: String {
        return self.allowedWebsites().isEmpty == false
            ? String(localized: "Internote asks you before a link is read, except for public notes and the websites you always allow.")
            : String(localized: "Internote asks you before a link is read, except for public notes.")
    }

    private static func text(for reports: [LinkReport]) -> String {
        let names = { (outcomes: [LinkReport.Outcome]) in
            return reports.filter { outcomes.contains($0.outcome) }.map { report in
                let name = Self.name(of: report.request)
                return report.outcome == .shortened ? String(localized: "\(name) (only the beginning)") : name
            }.joined(separator: ", ")
        }
        let read = names([.read, .shortened])
        let refused = names([.refused])
        let failed = names([.failed])
        let withheld = names([.withheld])
        return [
            read.isEmpty == true ? "" : String(localized: "Read: \(read)."), refused.isEmpty == true ? "" : String(localized: "Not allowed: \(refused)."),
            withheld.isEmpty == true ? "" : String(localized: "Private, not read: \(withheld)."), failed.isEmpty == true ? "" : String(localized: "Couldn't be read: \(failed).")
        ].filter { $0.isEmpty == false }.joined(separator: " ")
    }

    private static func name(of request: LinkRequest) -> String {
        switch request {
            case .note(let title):
                return "“\(title)”"
            case .page(let address):
                return address.displayName
        }
    }

    /// The question about a link, with the whole address: any part of it can carry something to the website.
    private func question(about request: LinkRequest) -> String {
        let name = self.shownChoice.provider.displayName
        switch request {
            case .note(let title):
                return String(localized: "Let \(name) read the note “\(title)”?")
            case .page(let address):
                return String(localized: "Let \(name) read this web page?\n\(address.url.absoluteString)")
        }
    }

    /// The question whether protected notes may be sent, with the first of their titles.
    private func sendingQuestion(about titles: [String]) -> String {
        let name = self.shownChoice.provider.displayName
        return titles.count == 1
            ? String(localized: "Send the protected note \(Self.list(titles)) to \(name)?")
            : String(localized: "Send \(titles.count) protected notes to \(name)?\n\(Self.list(titles))")
    }

    // MARK: - Answer

    private func receive(_ progress: AIProgress) -> Void {
        guard case .text(let piece) = progress else {
            self.text = ""
            self.showAnswer()
            return
        }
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
        let isRunning = self.state.isRunning
        let canUse = isRunning == false && self.text.isEmpty == false
        self.view.hasAnswer = self.state != .idle
        self.view.answerScroll.isHidden = self.text.isEmpty
        self.view.stopButton.isHidden = isRunning == false
        for button in [self.view.copyButton, self.view.insertButton, self.view.saveButton] {
            button.isHidden = canUse == false
        }
        self.view.insertButton.isEnabled = self.canInsert()
        self.view.saveButton.isEnabled = self.isSaving == false
        self.view.question = nil
        self.view.questionLabel.toolTip = nil
        self.view.website = nil
        self.view.isAskingToSend = false
        var isBusy = isRunning
        self.view.stateLabel.textColor = .secondaryLabelColor
        switch self.state {
            case .idle:
                self.view.stateLabel.stringValue = ""
            case .confirming(let notes):
                let titles = notes.filter { $0.sharing != .public }.map(\.title)
                self.view.question = self.sendingQuestion(about: titles)
                self.view.questionLabel.toolTip = titles.joined(separator: "\n")
                self.view.isAskingToSend = true
                self.view.stateLabel.stringValue = String(localized: "Nothing is sent yet.")
                isBusy = false
            case .waiting:
                self.view.stateLabel.stringValue = self.text.isEmpty == true ? String(localized: "Thinking…") : String(localized: "Writing…")
            case .asking(let request):
                self.view.question = self.question(about: request)
                if case .page(let address) = request {
                    self.view.website = WebDomain(of: address)
                }
                self.view.stateLabel.stringValue = String(localized: "Waiting for you")
                isBusy = false
            case .reading(let request):
                self.view.stateLabel.stringValue = String(localized: "Reading \(Self.name(of: request))…")
            case .complete:
                self.view.stateLabel.stringValue = String(localized: "The answer is complete.")
            case .failed(let reason):
                self.view.stateLabel.stringValue = reason
                self.view.stateLabel.textColor = .systemRed
        }
        self.view.progress.isHidden = isBusy == false
        if isBusy == true {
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
        if case .confirming = self.state {
            self.cancelSending()
            return
        }
        self.answerTask?.cancel()
        self.decide(false)
    }

    private var canUseAnswer: Bool {
        return self.state.isRunning == false && self.text.isEmpty == false
    }

    @objc internal func copyAnswer(_ sender: Any?) -> Void {
        if self.canUseAnswer == true {
            self.copy(self.text)
        }
    }

    internal func copy(_ answer: String) -> Void {
        self.pasteboard.clearContents()
        self.pasteboard.setString(answer, forType: .string)
    }

    /// Puts the answer into the note and closes the popup, so the user sees it there.
    @objc internal func insert(_ sender: Any?) -> Void {
        if self.canUseAnswer == true, self.canInsert() == true {
            self.close()
            self.onInsert(self.text)
        }
    }

    /// Saves the answer that shows now, once. Its end only matters here while that answer still shows and nothing else is asked.
    @objc internal func saveAnswer(_ sender: Any?) -> Void {
        guard self.canUseAnswer == true, self.isSaving == false else {
            return
        }
        let text = self.text
        let answer = self.answerCount
        let shown = self.showCount
        self.isSaving = true
        self.showState()
        self.saveTask = Task {
            let isSaved = await self.onSave(text)
            self.isSaving = false
            let isCurrent = answer == self.answerCount && self.state.isRunning == false
            if isSaved == false, isCurrent == true {
                self.finish(.failed(String(localized: "Internote couldn't save the answer as a note.")))
                return
            }
            self.showState()
            if isSaved == false {
                self.onUnsaved(text)
            }
            else if isCurrent == true, shown == self.showCount {
                self.close()
            }
        }
    }
}
