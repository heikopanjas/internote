import AppKit
import IntertextCore
import IntertextEditor
import IntertextPresentation
import IntertextStyle
import IntertextText

/// The note pane: shows the selected note's source in a TextKit 2 text view, styled with Intertext's presentation, and lets
/// the text view edit it natively.
///
/// The text is the note's source from its body on; the header before it (`NoteHeader`) stays hidden. Every change to the
/// text, typed, pasted, dropped, corrected, composed, or undone, reaches the text storage's delegate and goes to the library
/// as the same replacement of the source, so Intertext saves, journals, and indexes it. The presentation is then updated
/// incrementally and only the changed blocks are restyled; analysis runs on the main actor, since an incremental update takes
/// about a millisecond. Changes from elsewhere, such as Emacs or a ticked checkbox, replace the part of the text that differs,
/// as an edit the user can undo. Each open note has its own undo manager.
@MainActor
internal final class NoteEditorController: NSViewController, NSTextViewDelegate, @preconcurrency NSTextStorageDelegate {
    internal let textView = NoteTextView(frame: .zero)
    internal let banner = NoteBannerView()
    /// Says that what a link leads to isn't there.
    internal let notice = NoteNoticeView()
    /// Offers contexts and tags after `@` and `#`; off while the source shows.
    internal let mentionPicker: MentionPicker
    /// The note's title, contexts, and tags above the text; hidden while the source shows, which has them itself.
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
    /// What the note says about its sharing; nil without a word on it.
    internal var sharing: NoteSharing? {
        return self.source.flatMap(NoteSharing.init(source:))
    }
    /// The source of the open note.
    private var source: String? {
        return self.url.flatMap { self.library?.live.session.documents[$0]?.text.string }
    }
    /// Whether there is a note whose hidden header can be changed. The source shows the header itself, and while the
    /// app quits nothing changes anymore.
    internal var canEditHeader: Bool {
        return self.url != nil && self.isShowingSource == false && self.textView.isEditable == true
    }
    /// Called after the title was edited.
    internal var onTitleChange: () -> Void = {}
    /// Says why a note can't be opened, in place of its text.
    internal let failureLabel = NSTextField(labelWithString: "")
    /// The library the notes live in; set by the app when a notes folder opens.
    internal weak var library: NotesLibrary?
    /// Opens a link's destination, such as an `id:` link to another note or a web address.
    internal var onOpenLink: (String) -> Void = { _ in }
    internal private(set) var url: URL?
    internal private(set) var sessionView: ViewID?
    internal private(set) var snapshot: PresentationSnapshot?
    /// Where the text starts in the note's source, as a UTF-8 offset; the header before it is hidden.
    internal private(set) var bodyStart = 0
    /// The source revision the text shows.
    internal private(set) var revision: SourceRevision?
    /// The source the text shows, from `bodyStart` on: the one of `revision`, with everything typed since then while the note's own has moved on.
    /// Places in the text are places in this one.
    private var displayed = TextSnapshot()
    /// The latest switch between notes; switches run one after the other.
    internal private(set) var switchTask: Task<Void, Never>?
    /// The open note's undo history.
    internal private(set) var noteUndoManager = UndoManager()
    /// Whether the text shows the note's whole source, header included, in the source font (⌘.).
    internal private(set) var isShowingSource = false
    /// The undo history of the view that doesn't show, the note or its source, and the source it fits.
    private var historyBehind: (undoManager: UndoManager, source: String)?
    /// The note's folds while its source shows.
    private var foldsBehindSource = Folds()
    /// The look of the source.
    internal var sourceSettings = SourceSettings(fontFamily: SourceSettings.systemMono)
    /// The note the latest switch shows, or is about to; asking for it again changes nothing.
    internal private(set) var requestedURL: URL?
    /// Where the note opens that the latest switch is about to show; nil for its start.
    private var requestedPlace: NotePlace?
    /// The notes this tab showed before, and after going back, the ones it can go forward to.
    internal var history = BrowsingHistory<NotePlace>()
    private var tracker: PresentationTracker?
    private var analyzer: DocumentAnalyzer
    private var styler: NoteStyler
    private var settings: TypographySettings
    /// Set while the editor changes the text itself to follow the source, so the change isn't sent back.
    private var isFollowingSource = false
    private let transclusions: @Sendable (TransclusionBlock) -> [Block]

    /// `transclusions` gives the content a transclusion shows; none by default.
    internal init(settings: TypographySettings = .standard, transclusions: @escaping @Sendable (TransclusionBlock) -> [Block] = { _ in [] }) {
        let theme = NotesTheme.make(from: settings)
        self.transclusions = transclusions
        self.mentionPicker = MentionPicker(textView: self.textView)
        self.header = NoteHeaderView(inset: 0, body: self.textView)
        self.analyzer = DocumentAnalyzer(theme: theme, transclusions: transclusions)
        self.styler = NoteStyler(settings: settings)
        self.settings = settings
        super.init(nibName: nil, bundle: nil)
        self.titleView.apply(settings)
        self.titleView.sharedUndoManager = { [weak self] in
            return self?.noteUndoManager
        }
        self.titleView.onChange = { [weak self] title in
            self?.set(title: title)
        }
        for picker in [self.mentionPicker, self.titleView.mentionPicker] {
            picker.isEnabled = { [weak self] in
                return self?.isShowingSource == false
            }
            picker.onTake = { [weak self] mention in
                self?.set(mention, isOn: true)
            }
        }
        self.mentionBar.onRemove = { [weak self] mention in
            self?.set(mention, isOn: false)
        }
        self.header.propertyLine.note = { [weak self] in
            return self?.properties(path: \.lastPathComponent)
        }
        self.header.sharingBadge.onChoose = { [weak self] sharing in
            self?.set(sharing: sharing)
        }
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    override internal func loadView() {
        self.textView.editor = self
        self.textView.delegate = self
        self.textView.textStorage?.delegate = self
        self.textView.isRichText = false
        self.textView.allowsUndo = true
        self.textView.importsGraphics = false
        self.textView.isAutomaticQuoteSubstitutionEnabled = false
        self.textView.isAutomaticDashSubstitutionEnabled = false
        self.textView.isAutomaticTextReplacementEnabled = false
        self.textView.isAutomaticSpellingCorrectionEnabled = false
        self.textView.onInsetChange = { [weak self] inset in
            self?.header.inset = inset
        }
        self.textView.hidesDrawers = true
        self.textView.isKnownID = { [weak self] id in
            return self?.library?.isKnownID(id) == true
        }
        self.textView.margins = NSSize(width: 24, height: 20)
        self.textView.columnWidth = self.styler.columnWidth
        self.textView.isVerticallyResizable = true
        self.textView.autoresizingMask = [.width]
        let scrollView = NSScrollView()
        scrollView.documentView = self.textView
        scrollView.hasVerticalScroller = true
        self.failureLabel.textColor = .secondaryLabelColor
        self.failureLabel.alignment = .center
        self.failureLabel.lineBreakMode = .byWordWrapping
        self.failureLabel.maximumNumberOfLines = 0
        self.failureLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        self.banner.onResolve = { [weak self] keepingEdits in
            self?.resolveConflict(keepingEdits: keepingEdits)
        }
        self.banner.onRetry = { [weak self] in
            self?.saveAgain()
        }
        let stack = NSStackView(views: [self.banner, self.header, scrollView])
        stack.orientation = .vertical
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        self.failureLabel.translatesAutoresizingMaskIntoConstraints = false
        self.notice.translatesAutoresizingMaskIntoConstraints = false
        let view = NSView()
        view.addSubview(stack)
        view.addSubview(self.failureLabel)
        view.addSubview(self.notice)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.topAnchor),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.widthAnchor.constraint(equalTo: stack.widthAnchor),
            self.banner.widthAnchor.constraint(equalTo: stack.widthAnchor),
            self.header.widthAnchor.constraint(equalTo: stack.widthAnchor),
            self.notice.topAnchor.constraint(equalTo: scrollView.topAnchor, constant: 10),
            self.notice.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            self.notice.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -48),
            self.failureLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            self.failureLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            self.failureLabel.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -48)
        ])
        self.view = view
        self.showEmpty()
    }

    // MARK: - Notes

    /// Shows the note at `url`, or nothing; the note shown before is closed, which saves it. Asking again for the note that is
    /// shown, or about to be, changes nothing, so its caret, composition, and undo history stay; with a `place` it only goes there. A note opens at its
    /// start, or at `place`.
    @discardableResult
    internal func show(_ url: URL?, at place: NotePlace? = nil) -> Task<Void, Never> {
        let url = url?.standardizedFileURL
        if let current = self.switchTask, url == self.requestedURL {
            guard let place = place else {
                return current
            }
            return Task {
                await current.value
                if self.url == url {
                    self.go(to: place)
                }
            }
        }
        self.requestedURL = url
        self.requestedPlace = place
        let previous = self.switchTask
        let task = Task {
            await previous?.value
            await self.close()
            if let url = url {
                await self.open(url, at: place)
            }
        }
        self.switchTask = task
        return task
    }

    /// The note and where the user is in it, to come back to; nil without a note. The source has no place of its own: its caret is
    /// where the note shows the same text.
    internal var place: NotePlace? {
        guard let url = self.requestedURL else {
            return nil
        }
        guard url == self.url, let source = self.source else {
            return self.requestedPlace ?? NotePlace(id: url)
        }
        guard self.isShowingSource == true else {
            return NotePlace(id: url, caret: self.textView.selectedRange().location, scroll: self.textView.scrollPlace, folds: self.textView.folds)
        }
        let caret = Self.location(ofSource: self.sourceCaret, in: source, from: NoteHeader.end(of: source))
        return NotePlace(id: url, caret: caret, scroll: ScrollPlace(line: caret), folds: self.foldsBehindSource)
    }

    /// Goes to a place in the open note, as far as its text still has it.
    private func go(to place: NotePlace) -> Void {
        if let target = place.target, let source = self.source {
            self.go(to: Self.location(ofSource: target, in: source, from: self.bodyStart))
            return
        }
        let text = self.textView.string as NSString
        let caret = min(place.caret, text.length)
        self.textView.show(place.folds.restored(in: Outline(text)).revealing(caret))
        self.textView.setSelectedRange(NSRange(location: caret, length: 0))
        if let scroll = place.scroll {
            self.textView.scroll(to: ScrollPlace(line: min(scroll.line, text.length), part: scroll.part))
        }
        else {
            self.textView.scroll(.zero)
        }
    }

    /// Puts the caret into a line and the line to the top of the screen, with nothing folded in it.
    private func go(to location: Int) -> Void {
        let text = self.textView.string as NSString
        let line = text.paragraphRange(for: NSRange(location: min(location, text.length), length: 0))
        // The line below is hidden by a fold of the line itself, which opens too.
        self.textView.show(self.textView.folds.revealing(line.location).revealing(line.upperBound))
        self.textView.setSelectedRange(NSRange(location: line.location, length: 0))
        self.textView.scroll(to: ScrollPlace(line: line.location))
    }

    /// Where the caret is in the source, as a UTF-8 offset.
    private var sourceCaret: Int {
        let text = self.textView.string as NSString
        return self.bodyStart + SourceMap.utf8Length(of: text, in: NSRange(location: 0, length: self.textView.selectedRange().location))
    }

    /// Where a UTF-8 offset of the source is in the text that starts at `start` in it.
    private static func location(ofSource offset: Int, in source: String, from start: Int) -> Int {
        return String(decoding: source.utf8.dropFirst(start).prefix(max(offset - start, 0)), as: UTF8.self).utf16.count
    }

    /// Opens a session view on the note, or shows in the empty pane why it can't be opened. The pane holds no note then, so choosing the
    /// note again tries again.
    private func openView(on url: URL, in library: NotesLibrary) async -> ViewID? {
        do {
            return try await library.openView(on: url)
        }
        catch {
            if self.requestedURL == url {
                self.requestedURL = nil
            }
            let reason = (error as? LibraryError)?.reason ?? String(localized: "Its file no longer exists.")
            self.failureLabel.isHidden = false
            self.failureLabel.stringValue = String(localized: "Internote couldn't open “\(url.lastPathComponent)”. \(reason)")
            return nil
        }
    }

    private func open(_ url: URL, at place: NotePlace?) async -> Void {
        guard let library = self.library, let view = await self.openView(on: url, in: library), let document = library.live.session.documents[url] else {
            return
        }
        self.url = url
        self.sessionView = view
        self.isShowingSource = false
        self.textView.hidesDrawers = true
        self.textView.show(Folds())
        self.foldsBehindSource = Folds()
        let source = document.text.string
        let shown = self.shown(source)
        self.bodyStart = shown.bodyStart
        self.following {
            self.textView.textStorage?.setAttributedString(NSAttributedString(string: shown.text))
        }
        self.restyleAll()
        self.noteUndoManager = UndoManager()
        self.historyBehind = nil
        self.updateEditing()
        self.failureLabel.isHidden = true
        self.updateBanner()
        self.go(to: place ?? NotePlace(id: url))
    }

    private func close() async -> Void {
        self.finishMentions()
        let library = self.library
        let view = self.sessionView
        self.showEmpty()
        if let view = view {
            await library?.closeView(view)
        }
    }

    private func showEmpty() -> Void {
        _ = self.view
        self.mentionPicker.close()
        self.titleView.mentionPicker.close()
        self.notice.hide()
        self.url = nil
        self.sessionView = nil
        self.snapshot = nil
        self.tracker = nil
        self.revision = nil
        self.bodyStart = 0
        self.isShowingSource = false
        self.noteUndoManager = UndoManager()
        self.historyBehind = nil
        self.textView.show(Folds())
        self.following {
            self.textView.textStorage?.setAttributedString(NSAttributedString())
        }
        self.updateEditing()
        self.updateBanner()
        self.failureLabel.isHidden = true
        self.updateHeader()
    }

    /// The note's title for its tab, as the sidebar shows it, or the file name until the note is read; nil without a note.
    internal var noteTitle: String? {
        guard let url = self.requestedURL else {
            return nil
        }
        let fileName = url.deletingPathExtension().lastPathComponent
        guard let content = self.snapshot?.content, let source = self.source else {
            return fileName
        }
        return NoteRecord.title(of: content, source: source, fileName: fileName)
    }

    /// The text the editor shows of a source, and where it starts in the source: the body, or the whole source while it
    /// shows the source.
    private func shown(_ source: String) -> (text: String, bodyStart: Int) {
        let bodyStart = self.isShowingSource == true ? 0 : NoteHeader.end(of: source)
        return (String(decoding: source.utf8.dropFirst(bodyStart), as: UTF8.self), bodyStart)
    }

    /// Switches between the note and its whole source, header included, keeping the caret at the same place in the source
    /// where the other view shows it. Each has an undo history of its own, whose steps only fit the text they were made in: it comes back as long as
    /// nothing changed meanwhile, and starts over otherwise.
    internal func toggleSource() -> Void {
        self.finishMentions()
        guard let url = self.url, let document = self.library?.live.session.documents[url], let storage = self.textView.textStorage else {
            return
        }
        let caret = self.sourceCaret
        self.textView.breakUndoCoalescing()
        self.isShowingSource.toggle()
        self.textView.hidesDrawers = self.isShowingSource == false
        let source = document.text.string
        let shown = self.shown(source)
        self.bodyStart = shown.bodyStart
        let folds = self.isShowingSource == true ? Folds() : self.foldsBehindSource
        self.foldsBehindSource = self.isShowingSource == true ? self.textView.folds : Folds()
        self.textView.show(Folds())
        self.following {
            storage.setAttributedString(NSAttributedString(string: shown.text))
        }
        self.restyleAll()
        let history = (undoManager: self.noteUndoManager, source: source)
        self.noteUndoManager = self.historyBehind.flatMap { $0.source.isIdentical(to: source) == true ? $0.undoManager : nil } ?? UndoManager()
        self.historyBehind = history
        let location = Self.location(ofSource: caret, in: source, from: shown.bodyStart)
        // Nothing the caret is in stays folded.
        self.textView.show(folds.restored(in: Outline(storage.mutableString)).revealing(location))
        self.textView.setSelectedRange(NSRange(location: location, length: 0))
        self.textView.scrollRangeToVisible(self.textView.selectedRange())
    }

    /// Restyles the source after the Source settings changed.
    internal func apply(source settings: SourceSettings) -> Void {
        self.sourceSettings = settings
        if self.isShowingSource == true {
            self.textView.keepingScrollPosition {
                self.restyleAll()
            }
        }
    }

    /// Puts the title and the text on this paper.
    internal func apply(_ tone: PaperTone) -> Void {
        self.header.tone = tone
        self.textView.tone = tone
    }

    /// Restyles the open note after the Typography settings changed. Another line length only moves the column, so a slider can set it.
    internal func apply(_ settings: TypographySettings) -> Void {
        var previous = self.settings
        previous.lineLength = settings.lineLength
        previous.customLineLength = settings.customLineLength
        self.settings = settings
        guard previous != settings else {
            self.styler = NoteStyler(settings: settings, language: self.styler.language)
            self.textView.keepingScrollPosition {
                self.showColumn()
            }
            return
        }
        let theme = NotesTheme.make(from: settings)
        self.analyzer = DocumentAnalyzer(theme: theme, transclusions: self.transclusions)
        self.styler = NoteStyler(settings: settings)
        self.titleView.apply(settings)
        self.textView.keepingScrollPosition {
            self.restyleAll()
        }
    }

    // MARK: - Title, contexts, and tags

    /// What goes along with an AI query without a choice: the selected text, or else the whole note.
    internal var aiSource: AISource? {
        return self.url.map { url in
            return self.textView.selectedSource.map { .selection($0, of: self.textView.string, in: url) } ?? .note(url)
        }
    }

    /// What the popup for properties shows; nil without a note. `path` gives a note's place in the notes folder.
    internal func properties(path: (URL) -> String) -> NoteProperties? {
        guard let url = self.url, let source = self.source, let content = self.snapshot?.content else {
            return nil
        }
        return NoteProperties(
            file: NoteProperties.File(url: url, path: path(url)), sharing: NoteSharing(source: source), mentions: Self.mentions(in: source, content),
            isEditable: self.canEditHeader,
            created: content.metadata.fields["created"].flatMap { OrgTimestamp.date(from: $0) }, text: content.plainText)
    }

    /// The note as it is now, with edits that aren't saved yet, for paper: with the properties the note header shows, without the sharing.
    /// The source view makes no difference. Nil without a note.
    internal func printedNote() async -> PrintedNote? {
        guard let note = self.properties(path: \.lastPathComponent), let source = self.source, let fields = self.snapshot?.content.metadata.fields, let name = self.noteTitle else {
            return nil
        }
        let settings = self.settings
        let display = self.header.propertiesDisplay
        let values = await NotePropertyValues.load(for: note)
        let mentions = display[.mentions].isInHeader == true ? note.mentions.map { "\($0.mention.kind.rawValue)\(Mention.displayName($0.mention.name))" } : []
        let texts = note.lineTexts(of: Set(NoteProperty.allCases.filter { display[$0].isInHeader == true }), values: values)
        let properties = [mentions.joined(separator: " ")].filter { $0.isEmpty == false } + texts
        return PrintedNote(
            title: NoteTitle.title(in: source), name: name, properties: properties.joined(separator: PropertyLineView.separator),
            body: String(decoding: source.utf8.dropFirst(NoteHeader.end(of: source)), as: UTF8.self), language: fields["language"], settings: settings)
    }

    /// Puts an AI answer into the text as one step to undo, and the caret after it. A few words go right behind the caret or the selection,
    /// which stays; anything with lines or a structure of its own goes below that line.
    internal func insert(answer: String) -> Void {
        let text = self.textView.string as NSString
        let caret = self.textView.selectedRange().upperBound
        let line = text.paragraphRange(for: NSRange(location: caret, length: 0))
        let content = text.substring(with: line).trimmingCharacters(in: .whitespacesAndNewlines)
        let isStructure = answer.contains(where: \.isNewline) == true || answer.prefixMatch(of: #/\*+ |[-+] |\d+[.)] |#|\|/#) != nil
        var place = caret
        var insertion = answer
        if isStructure == true, content.isEmpty == false {
            var end = 0
            text.getParagraphStart(nil, end: nil, contentsEnd: &end, for: NSRange(location: caret, length: 0))
            place = end
            insertion = "\n" + answer
        }
        self.textView.breakUndoCoalescing()
        self.textView.insertText(insertion, replacementRange: NSRange(location: place, length: 0))
        self.textView.breakUndoCoalescing()
        self.textView.setSelectedRange(NSRange(location: place + (insertion as NSString).length, length: 0))
        self.textView.scrollRangeToVisible(self.textView.selectedRange())
    }

    /// Shows the note's title, contexts, tags, and sharing above the text, or hides them with the focus going to the text.
    private func updateHeader() -> Void {
        guard self.isShowingSource == false, let url = self.url, let document = self.library?.live.session.documents[url], let content = self.snapshot?.content else {
            if self.titleView.isFocused == true {
                self.view.window?.makeFirstResponder(self.textView)
            }
            self.header.show([])
            self.header.isHidden = true
            if self.url == nil {
                self.header.propertyLine.noteChanged(nil)
            }
            return
        }
        self.header.isHidden = false
        self.header.sharingBadge.own = self.sharing
        self.titleView.show(NoteTitle.title(in: document.text.string) ?? "")
        self.header.show(Self.mentions(in: document.text.string, content))
        self.header.propertyLine.noteChanged(url)
    }

    private static func mentions(in source: String, _ content: Document) -> [ShownMention] {
        let fileTags = NoteFileTags.mentions(in: source).map { ShownMention(mention: $0, isRemovable: true) }
        return ShownMention.unique(fileTags + NoteRecord.sourceMentions(in: content).map { ShownMention(mention: $0, isRemovable: false) })
    }

    /// Whether nothing in the note can be changed, as while the app quits, when it could no longer be saved.
    internal var isFrozen = false {
        didSet {
            self.updateEditing()
        }
    }

    private func updateEditing() -> Void {
        self.textView.isEditable = self.url != nil && self.isFrozen == false
        self.titleView.textView.isEditable = self.isFrozen == false
        self.header.sharingBadge.isEnabled = self.isFrozen == false
    }

    /// Takes names that are still being typed out of the text and the title, as before the user saves. Autosave leaves them alone.
    internal func finishMentions() -> Void {
        self.mentionPicker.finish()
        self.titleView.mentionPicker.finish()
    }

    /// Writes the title into the note. The title's text view has the edit in the undo history, and undoing it comes here too.
    /// The source has the title itself, so the hidden one is out of date while it shows.
    private func set(title: String) -> Void {
        if self.isShowingSource == false, self.editHeader({ $0.setTitle(title, in: $1) }) == true {
            self.onTitleChange()
        }
    }

    /// Changes the note's header through the library. The text doesn't show it, so only the presentation is updated and the
    /// text keeps its styling, unless the text didn't show the latest source or the edit moved the line where it starts.
    /// Returns whether anything changed.
    private func editHeader(_ edit: (NotesLibrary, URL) -> [DocumentChange]) -> Bool {
        guard let url = self.url, let library = self.library else {
            return false
        }
        let isCurrent = library.live.session.documents[url]?.revision == self.revision
        let changes = edit(library, url)
        guard changes.isEmpty == false else {
            return false
        }
        if isCurrent == true, self.isShowingSource == false, let document = library.live.session.documents[url], let snapshot = self.snapshot, var tracker = self.tracker {
            let shown = self.shown(document.text.string)
            if shown.text.isIdentical(to: self.textView.string) == true {
                let updated = self.analyzer.update(snapshot, to: document, through: changes.map(\.replacements))
                tracker.sourceChanged(to: document.revision)
                _ = tracker.offer(updated)
                self.snapshot = updated
                self.tracker = tracker
                self.revision = document.revision
                self.displayed = document.text
                self.bodyStart = shown.bodyStart
                self.updateHeader()
            }
        }
        self.followSource()
        return true
    }

    /// Adds a context or a tag to the note's file tags, or takes it out. The text stays the same, so its undo history does too,
    /// and the change is part of it.
    internal func set(_ mention: Mention, isOn: Bool) -> Void {
        if self.isFrozen == false, self.editHeader({ $0.setMention(mention, isOn: isOn, in: $1) }) == true {
            self.noteUndoManager.registerUndo(withTarget: self) { editor in
                editor.set(mention, isOn: isOn == false)
            }
        }
    }

    /// Gives the note this sharing, or takes its own away for nil.
    internal func set(sharing: NoteSharing?) -> Void {
        self.changeSharing { NoteSharing.setting(sharing, in: $0) }
    }

    /// Changes the lines for the sharing in the note's header, which the text doesn't show, as a step of its own to undo. Undoing brings back
    /// every line as it was. When the header changed in between, it brings back what the lines meant together, so never less protection.
    private func changeSharing(_ edits: @escaping (String) -> [TextReplacement]) -> Void {
        guard self.canEditHeader == true else {
            return
        }
        let earlier = self.sharing
        var inverse: HeaderInverse?
        self.textView.breakUndoCoalescing()
        let isChanged = self.editHeader { library, url in
            return library.editHeader(of: url) { source in
                let changes = edits(source)
                inverse = HeaderInverse(of: changes, in: source)
                return changes
            }
        }
        if isChanged == true {
            self.noteUndoManager.registerUndo(withTarget: self) { editor in
                editor.changeSharing { inverse?.edits(in: $0) ?? NoteSharing.setting(earlier, in: $0) }
            }
        }
    }

    /// Follows the library: a reload or any other change to the open note's source, such as a ticked checkbox, shows in the
    /// text, and a conflict or a failed save shows the banner.
    internal func handle(_ event: LibraryEvent) -> Void {
        switch event {
            case .reloaded(let url, _) where url == self.url, .indexed(let url) where url == self.url, .edited(let url) where url == self.url:
                self.followSource()
                self.propertiesChanged()
            case .conflict(let url) where url == self.url, .saveFailed(let url) where url == self.url:
                self.updateBanner()
            default:
                break
        }
    }

    /// The text or the file changed, and with it the size or the dates above the text. The source doesn't show them.
    private func propertiesChanged() -> Void {
        if self.isShowingSource == false {
            self.header.propertyLine.noteChanged(self.url)
        }
    }

    private func resolveConflict(keepingEdits: Bool) -> Void {
        guard let library = self.library, let url = self.url else {
            return
        }
        Task {
            _ = await library.resolveConflict(in: url, keepingEdits: keepingEdits)
            self.followSource()
            self.updateBanner()
        }
    }

    /// Shows what keeps the note from being saved, if anything does.
    private func updateBanner() -> Void {
        guard let library = self.library, let url = self.url else {
            self.banner.show(nil)
            return
        }
        self.banner.show(library.live.conflict(in: url) == nil ? library.saveFailures[url].map { .saveFailed($0) } : .conflict)
    }

    private func saveAgain() -> Void {
        if let library = self.library, let url = self.url {
            Task {
                await library.save(url)
            }
        }
    }

    /// Ticks the checkbox at a source offset, with its parents and counters, and saves the note.
    internal func toggleCheckbox(at offset: Int) -> Void {
        guard let library = self.library, let url = self.url else {
            return
        }
        Task {
            try? await library.toggleCheckbox(in: url, at: offset)
            self.followSource()
        }
    }

    // MARK: - Following the source

    private func following(_ change: () -> Void) -> Void {
        self.isFollowingSource = true
        change()
        self.isFollowingSource = false
    }

    /// Analyzes the whole note again and restyles all of its text.
    private func restyleAll() -> Void {
        guard let url = self.url, let document = self.library?.live.session.documents[url], let storage = self.textView.textStorage else {
            return
        }
        let snapshot = self.analyzer.analyze(document)
        var tracker = PresentationTracker(document: url)
        _ = tracker.offer(snapshot)
        self.snapshot = snapshot
        self.tracker = tracker
        self.revision = document.revision
        self.displayed = document.text
        self.styler.language = snapshot.content.metadata.fields["language"]
        self.showColumn()
        let whole = NSRange(location: 0, length: storage.length)
        if self.isShowingSource == true {
            self.sourceSettings.style(storage, in: whole)
            self.textView.typingAttributes = self.sourceSettings.attributes
        }
        else {
            self.styler.style(storage, in: whole, bodyStart: self.bodyStart, snapshot: snapshot)
        }
        self.underlineMarkedText(in: storage)
        self.updateHeader()
    }

    /// The source is as wide as the window.
    private func showColumn() -> Void {
        self.textView.columnWidth = self.isShowingSource == true ? nil : self.styler.columnWidth
    }

    /// After styling a composition keeps its underline.
    private func underlineMarkedText(in storage: NSTextStorage) -> Void {
        if self.textView.hasMarkedText() == true, let marked = self.textView.markedTextAttributes {
            storage.addAttributes(marked, range: NSIntersectionRange(self.textView.markedRange(), NSRange(location: 0, length: storage.length)))
        }
    }

    /// Shows a source the text doesn't follow yet, such as one Emacs or a ticked checkbox changed: the part of the text that
    /// differs is replaced as one edit the user can undo, and the note is restyled. `force` follows even at the revision the
    /// text shows, as after the note's ID went into a source the text shows whole.
    internal func followSource(force: Bool = false) -> Void {
        guard let url = self.url, let document = self.library?.live.session.documents[url], document.revision != self.revision || force == true,
            let storage = self.textView.textStorage
        else {
            return
        }
        let shown = self.shown(document.text.string)
        self.bodyStart = shown.bodyStart
        let selection = self.textView.selectedRange()
        // A copy, since the storage's own string changes with it.
        let old = NSString(string: storage.string)
        let new = shown.text as NSString
        let (range, replacement) = TextDifference.between(old, and: new)
        let place = { (location: Int) in TextDifference.place(of: location, from: old, to: new) }
        self.textView.keepingScrollPosition(place: place) {
            if range.length > 0 || replacement.isEmpty == false {
                self.following {
                    if self.textView.shouldChangeText(in: range, replacementString: replacement) == true {
                        storage.replaceCharacters(in: range, with: replacement)
                        self.textView.didChangeText()
                    }
                }
            }
            self.restyleAll()
        }
        let kept = NSRange(location: place(selection.location), length: place(selection.upperBound) - place(selection.location))
        if self.textView.hasMarkedText() == false, self.textView.selectedRange() != kept {
            self.textView.setSelectedRange(kept)
        }
    }

    // MARK: - Editing

    /// Every change of characters in the text goes to the library as the same replacement of the source.
    internal func textStorage(
        _ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions, range editedRange: NSRange, changeInLength delta: Int
    ) {
        if editedMask.contains(.editedCharacters) == true {
            self.textView.hiddenLinesFollow(editedRange, changeInLength: delta)
        }
        if editedMask.contains(.editedCharacters) == true, self.isFollowingSource == false {
            self.textChanged(in: editedRange, changeInLength: delta, storage: textStorage)
        }
    }

    private func textChanged(in edited: NSRange, changeInLength delta: Int, storage: NSTextStorage) -> Void {
        guard let url = self.url, let library = self.library, let document = library.live.session.documents[url] else {
            return
        }
        // Both ends come from the text the view had, whatever the note's source is by now.
        let string = storage.mutableString
        let displayed = self.displayed
        let before = displayed.utf8Count
        let start = self.bodyStart + SourceMap.utf8Length(of: string, in: NSRange(location: 0, length: edited.location))
        let end = before - SourceMap.utf8Length(of: string, in: NSRange(location: edited.upperBound, length: string.length - edited.upperBound))
        var replacement = string.substring(with: edited)
        // A header without a final newline gets one before the body's first text.
        let needsNewline = start == before && start == self.bodyStart && start > 0 && displayed.text(in: (start - 1) ..< start)?.utf8.first.map(SourceLines.isBreak) != true
        replacement = needsNewline == true ? "\n" + replacement : replacement
        self.bodyStart += needsNewline == true ? 1 : 0
        guard document.revision == self.revision else {
            self.merge(TextReplacement(range: start ..< end, text: replacement), into: document, of: library)
            self.show(TextReplacement(range: start ..< end, text: replacement), in: edited, of: storage)
            return
        }
        let changes = library.replace(start ..< end, with: replacement, in: url).filter { $0.document == url }
        // The first change brings the note's ID, mostly into the header, which moves the body. In a whole source, or in a drawer the text
        // shows because it isn't on the first line, the ID shows up in the text.
        if let id = changes.dropFirst().last?.replacements.first, self.isShowingSource == false, id.range.lowerBound <= self.bodyStart {
            self.bodyStart += id.text.utf8.count
        }
        else if let first = changes.first, changes.count > 1 {
            self.revision = first.revision
            self.show(TextReplacement(range: start ..< end, text: replacement), in: edited, of: storage)
            return
        }
        if let changed = library.live.session.documents[url], let snapshot = self.snapshot, let tracker = self.tracker {
            let changesHeader = document.text.text(in: start ..< end).map { Self.changesHeader(string, edited: edited, removed: $0) } != false
            self.update(snapshot, tracker: tracker, through: changes, to: changed, edited: edited, storage: storage, changesHeader: changesHeader)
        }
    }

    /// Takes an edit into a source that moved on before the text followed it, such as by its new ID, a deletion in the sidebar, or a ticked checkbox.
    private func merge(_ edit: TextReplacement, into document: SourceDocument, of library: NotesLibrary) -> Void {
        let merge = SourceMerge(edit, from: self.displayed, to: document.text)
        if let merged = merge.edit {
            _ = library.replace(merged.range, with: merged.text, in: document.identity.uri)
        }
        if merge.isOverlapping == true {
            self.notice.show(String(localized: "This passage was changed elsewhere while you were typing. Check what is there now."))
        }
    }

    /// The text has the edit, but not yet what else changed in the source. It follows at once, only not while the text storage processes an edit, since
    /// characters can't change then.
    private func show(_ edit: TextReplacement, in edited: NSRange, of storage: NSTextStorage) -> Void {
        if let displayed = self.displayed.replacing(edit.range, with: edit.text) {
            self.displayed = displayed
        }
        if self.isShowingSource == true {
            self.sourceSettings.style(storage, in: edited)
        }
        Task {
            self.followSource(force: true)
        }
    }

    /// Whether an edit can change the title, the contexts, or the tags: only headings, keywords, blocks, and drawers do, whose lines start
    /// with a sign. Reading them all again takes a long note a good part of the time a keystroke has.
    private static func changesHeader(_ string: NSString, edited: NSRange, removed: String) -> Bool {
        let lines = string.paragraphRange(for: edited)
        let before = string.substring(with: NSRange(location: lines.location, length: edited.location - lines.location))
        let after = string.substring(with: NSRange(location: edited.upperBound, length: lines.upperBound - edited.upperBound))
        return [string.substring(with: lines), before + removed + after].contains { text in
            return text.contains(/(?m)^[ \t]*[*#:]/)
        }
    }

    /// Updates the presentation through `changes` and restyles the edited lines and the blocks the update replaced.
    private func update(
        _ snapshot: PresentationSnapshot, tracker: PresentationTracker, through changes: [DocumentChange], to document: SourceDocument, edited: NSRange,
        storage: NSTextStorage, changesHeader: Bool
    ) -> Void {
        var tracker = tracker
        let updated = self.analyzer.update(snapshot, to: document, through: changes.map(\.replacements))
        tracker.sourceChanged(to: document.revision)
        var blocks = 0 ..< 0
        if let update = tracker.offer(updated) {
            blocks = update.insertedBlocks
        }
        self.snapshot = updated
        self.tracker = tracker
        self.revision = document.revision
        self.displayed = document.text
        // The source restyles just the edited lines: a line that became blank, or stopped being blank, changes its spacing.
        guard self.isShowingSource == false else {
            self.sourceSettings.style(storage, in: edited)
            return
        }
        // The restyled lines grow until they hold every replaced block.
        let string = storage.mutableString
        var region = string.paragraphRange(for: edited)
        var sourceStart = self.bodyStart + SourceMap.utf8Length(of: string, in: NSRange(location: 0, length: region.location))
        var sourceEnd = sourceStart + SourceMap.utf8Length(of: string, in: region)
        var first = sourceStart
        var last = sourceEnd
        for source in blocks.compactMap({ updated.block(at: $0)?.source }) {
            first = min(first, source.lowerBound)
            last = max(last, source.upperBound)
        }
        while region.location > 0, sourceStart > first {
            let line = string.paragraphRange(for: NSRange(location: region.location - 1, length: 0))
            sourceStart -= SourceMap.utf8Length(of: string, in: line)
            region = NSUnionRange(region, line)
        }
        while region.upperBound < string.length, sourceEnd < last {
            let line = string.paragraphRange(for: NSRange(location: region.upperBound, length: 0))
            sourceEnd += SourceMap.utf8Length(of: string, in: line)
            region = NSUnionRange(region, line)
        }
        let candidates = max(blocks.lowerBound - 1, 0) ..< min(blocks.upperBound + 1, updated.blockCount)
        self.styler.style(storage, in: region, bodyStart: self.bodyStart, snapshot: updated, blocks: blocks.isEmpty == true ? nil : candidates)
        self.underlineMarkedText(in: storage)
        if changesHeader == true {
            self.updateHeader()
        }
    }

    /// Return in a list item continues the list with the same marker: numbers count up, and checkboxes start unticked. Return
    /// in an item with nothing but its marker ends the list instead. Returns false when Return is an ordinary newline.
    internal func continueList() -> Bool {
        let selection = self.textView.selectedRange()
        let string = self.textView.string as NSString
        let line = string.paragraphRange(for: NSRange(location: selection.location, length: 0))
        let before = string.substring(with: NSRange(location: line.location, length: selection.location - line.location))
        guard selection.length == 0, let match = before.firstMatch(of: /^(\s*)([-+*]|\d+[.)])(\s+)(\[[ xX-]\]\s+)?/), match.1.isEmpty == false || match.2 != "*"
        else {
            return false
        }
        let after = string.substring(with: NSRange(location: selection.location, length: line.upperBound - selection.location))
        if match.output.0.count == before.count, after.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true {
            self.textView.insertText("", replacementRange: NSRange(location: line.location, length: selection.location - line.location))
            return true
        }
        var bullet = String(match.2)
        // A number too large to count on stays the same.
        if let number = Int(bullet.dropLast()), number < Int.max {
            bullet = "\(number + 1)\(bullet.suffix(1))"
        }
        self.textView.insertText("\n\(match.1)\(bullet)\(match.3)" + (match.4 == nil ? "" : "[ ] "), replacementRange: selection)
        return true
    }

    // MARK: - Text view delegate

    internal func textDidChange(_ notification: Notification) {
        self.mentionPicker.textDidChange()
        self.propertiesChanged()
    }

    internal func textViewDidChangeSelection(_ notification: Notification) {
        self.mentionPicker.follow()
    }

    internal func textDidEndEditing(_ notification: Notification) {
        // The next edit in the shared history may be the title's.
        self.textView.breakUndoCoalescing()
        self.mentionPicker.leave()
    }

    internal func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        return self.mentionPicker.handle(commandSelector) == true || self.fold(commandSelector) == true || self.titleView.handleInBody(commandSelector) == true
    }

    /// Tab on a heading opens or folds its next level, and ⇧Tab everything below it. The source always shows whole.
    private func fold(_ command: Selector) -> Bool {
        let isSection = command == #selector(NSResponder.insertBacktab(_:))
        return self.isShowingSource == false && (isSection == true || command == #selector(NSResponder.insertTab(_:))) && self.textView.toggleFold(wholeSection: isSection)
    }

    internal func undoManager(for view: NSTextView) -> UndoManager? {
        return self.noteUndoManager
    }

    /// A checkbox's link ticks it and brings the caret to its item: AppKit leaves the caret alone when a link is clicked, so it would stay
    /// where it was, in a note just opened at the top. Every other link opens through the owner.
    internal func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        let destination = NoteStyler.destination(of: link)
        if destination == NoteStyler.checkboxLink, let storage = textView.textStorage {
            var box = NSRange()
            storage.attribute(.link, at: charIndex, longestEffectiveRange: &box, in: NSRange(location: 0, length: storage.length))
            // After the space behind the checkbox; an item always has one there, or its line ends.
            let hasSpace = box.upperBound < storage.length && storage.mutableString.character(at: box.upperBound) == 0x20
            textView.setSelectedRange(NSRange(location: box.upperBound + (hasSpace == true ? 1 : 0), length: 0))
            self.toggleCheckbox(at: self.bodyStart + SourceMap.utf8Length(of: storage.mutableString, in: NSRange(location: 0, length: charIndex)))
        }
        else {
            self.onOpenLink(destination)
        }
        return true
    }
}
