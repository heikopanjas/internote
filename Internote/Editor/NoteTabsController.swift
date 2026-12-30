import AppKit

/// The open notes, one tab each, and the editor of the active one.
///
/// Every tab has its own `NoteEditorController`, so its text, caret, scroll position, undo history, and conflict banner
/// stay while another tab is active. A note is open in at most one tab: opening it again activates that tab. Without tabs
/// the pane is empty, and opening a note makes the first tab.
@MainActor
internal final class NoteTabsController: NSViewController {
    internal let tabBar = NoteTabBarView()
    internal private(set) var editors: [NoteEditorController] = []
    /// The active tab; nil without tabs.
    internal private(set) var activeIndex: Int?
    /// The library the notes live in; every editor gets it.
    internal weak var library: NotesLibrary? {
        didSet {
            for editor in self.editors {
                editor.library = self.library
            }
        }
    }
    /// Opens a link's destination from any tab, with the note the link is in, and with `true` in a new tab.
    internal var onOpenLink: (String, URL?, Bool) -> Void = { _, _, _ in }
    /// Called for ⌘L in the text of a tab.
    internal var onInsertLink: (NoteEditorController) -> Void = { _ in }
    /// Whether the current event is a click with ⌘ held, which opens a link in a new tab.
    internal var isCommandClick: () -> Bool = {
        return SidebarViewController.isCommandClick(NSApp.currentEvent)
    }
    /// The contexts and tags to offer while typing in any tab.
    internal var mentionSuggestions: () async -> MentionSuggestions = { MentionSuggestions() }
    /// Called with the note of the tab that became active, or nil.
    internal var onActivate: (URL?) -> Void = { _ in }
    /// Called when the open notes or the active tab changed, so they can be restored at the next launch.
    internal var onChange: () -> Void = {}
    /// Called with whether the active tab can go back, and forward.
    internal var onHistoryChange: (Bool, Bool) -> Void = { _, _ in }
    private var settings: TypographySettings
    /// The look of the source, for every tab.
    internal var sourceSettings = SourceSettings(fontFamily: SourceSettings.systemMono) {
        didSet {
            for editor in self.editors {
                editor.apply(source: self.sourceSettings)
            }
        }
    }
    /// How every tab shows the sharing of its note.
    internal var propertiesDisplay = PropertiesDisplay() {
        didSet {
            for editor in self.editors {
                editor.header.propertiesDisplay = self.propertiesDisplay
            }
        }
    }
    /// The paper of every tab's note, and of the pane without one, which is the window's color in white.
    internal var tone = PaperTone.white {
        didSet {
            self.showTone()
            for editor in self.editors {
                editor.apply(self.tone)
            }
        }
    }
    /// The tab the last open replaced the note of, the note it showed before with its history, and when: the first click of a double-click
    /// opens the note in the active tab, so the second gives that tab its note back and opens a new one.
    private var lastReplacement: (editor: NoteEditorController, previous: NotePlace?, history: BrowsingHistory<NotePlace>, time: ContinuousClock.Instant)?
    /// How long after a replacement a request for a new tab takes it back; the clock is a seam for tests.
    internal var replacementWindow: Duration = .seconds(1)
    internal var now: () -> ContinuousClock.Instant = { ContinuousClock.now }

    internal init(settings: TypographySettings = .standard) {
        self.settings = settings
        super.init(nibName: nil, bundle: nil)
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    override internal func loadView() {
        self.view = NSView()
        self.view.wantsLayer = true
        self.showTone()
        self.tabBar.onSelect = { [weak self] index in
            self?.activate(index)
        }
        self.tabBar.onClose = { [weak self] index in
            self?.closeTab(at: index)
        }
        self.refresh()
    }

    private func showTone() -> Void {
        self.viewIfLoaded?.layer?.backgroundColor = self.tone == .white ? nil : self.tone.page.cgColor
    }

    /// The active tab's editor; nil without tabs.
    internal var activeEditor: NoteEditorController? {
        _ = self.view
        return self.activeIndex.map { self.editors[$0] }
    }

    /// The notes of the tabs, left to right; empty tabs left out.
    internal var openURLs: [URL] {
        return self.editors.compactMap(\.requestedURL)
    }

    private func makeEditor() -> NoteEditorController {
        let editor = NoteEditorController(settings: self.settings)
        editor.library = self.library
        editor.sourceSettings = self.sourceSettings
        editor.header.propertiesDisplay = self.propertiesDisplay
        editor.apply(self.tone)
        editor.isFrozen = self.isFrozen
        editor.onOpenLink = { [weak self, weak editor] destination in
            self?.onOpenLink(destination, editor?.url, self?.isCommandClick() == true)
        }
        editor.textView.onInsertLink = { [weak self, weak editor] in
            if let editor = editor {
                self?.onInsertLink(editor)
            }
        }
        editor.suggestions = self.mentionSuggestions
        editor.onTitleChange = { [weak self] in
            self?.refresh()
        }
        return editor
    }

    // MARK: - Tabs

    /// Shows the note in the active tab, or in a new one; a note open in another tab activates that tab instead. Without
    /// tabs, the note gets the first one. A new tab for the note the active tab got a moment ago, as from a double-click,
    /// gives the active tab its previous note back.
    ///
    /// The note it replaces becomes a step in the tab's history. A link can also lead to another tab, where that note then is the last step, or to
    /// another part of the same note, `target`, a UTF-8 offset in its source.
    @discardableResult
    internal func open(_ url: URL, inNewTab: Bool = false, isLink: Bool = false, target: Int? = nil) -> Task<Void, Never> {
        _ = self.view
        let url = url.standardizedFileURL
        let place = target.map { NotePlace(id: url, target: $0) }
        let replacement = self.lastReplacement
        self.lastReplacement = nil
        if inNewTab == true, let replacement = replacement, replacement.editor === self.activeEditor, replacement.editor.requestedURL == url,
            self.now() - replacement.time < self.replacementWindow
        {
            if let previous = replacement.previous {
                replacement.editor.history = replacement.history
                replacement.editor.show(previous.id, at: previous)
            }
            else {
                // The tab was empty: the note stays in it, which is a new tab already.
                return self.refreshing(after: replacement.editor.show(url, at: place))
            }
        }
        if let index = self.editors.firstIndex(where: { $0.requestedURL == url }) {
            if isLink == true, index != self.activeIndex || target != nil, let origin = self.activeEditor?.place {
                self.editors[index].history.leave(origin, isOnlyStep: index != self.activeIndex)
            }
            self.activate(index)
            return self.refreshing(after: self.editors[index].show(url, at: place))
        }
        if let editor = self.activeEditor, inNewTab == false {
            let previous = editor.place
            self.lastReplacement = (editor, previous, editor.history, self.now())
            if let previous = previous {
                editor.history.leave(previous)
            }
            return self.replacingNote(of: editor, with: url, at: place)
        }
        self.editors.append(self.makeEditor())
        self.activate(self.editors.count - 1)
        return self.refreshing(after: self.editors[self.editors.count - 1].show(url, at: place))
    }

    /// Shows another note in the active tab, and tells the owner, whose sidebar follows.
    private func replacingNote(of editor: NoteEditorController, with url: URL, at place: NotePlace? = nil) -> Task<Void, Never> {
        let task = editor.show(url, at: place)
        self.onActivate(url)
        return self.refreshing(after: task)
    }

    // MARK: - History

    /// Goes one step back or forward from the active tab's note, to the place where the user left the other one; nothing without a step.
    ///
    /// A note is open in one tab only. If the other one is in a tab of its own, that becomes active, and the way back to this one starts there.
    @discardableResult
    internal func go(_ direction: BrowsingHistory<NotePlace>.Direction) -> Task<Void, Never>? {
        guard let editor = self.activeEditor, let place = editor.history.take(direction) else {
            return nil
        }
        self.lastReplacement = nil
        let index = self.editors.firstIndex { $0.requestedURL == place.id }
        if let left = editor.place {
            (index.map { self.editors[$0] } ?? editor).history.add(left, direction.opposite)
        }
        if let index = index {
            self.activate(index)
            // In another tab the user finds the note as it is there.
            return self.refreshing(after: self.editors[index].show(place.id, at: self.editors[index] === editor ? place : nil))
        }
        return self.replacingNote(of: editor, with: place.id, at: place)
    }

    /// Takes a note that is gone out of every tab's history.
    private func forget(_ url: URL) -> Void {
        for editor in self.editors {
            editor.history.forget(url, current: editor.requestedURL)
        }
        self.showHistory()
    }

    private func showHistory() -> Void {
        let history = self.activeEditor?.history
        self.onHistoryChange(history?.canGo(.back) == true, history?.canGo(.forward) == true)
    }

    /// Opens notes in tabs of their own, in order, and activates the one of `active`, else the last one, as at launch.
    internal func restore(_ urls: [URL], active: URL?) async -> Void {
        for url in urls {
            await self.open(url, inNewTab: true).value
        }
        if let index = self.editors.firstIndex(where: { $0.requestedURL == active?.standardizedFileURL && active != nil }) {
            self.activate(index)
        }
    }

    /// Adds an empty tab and activates it.
    internal func newTab() -> Void {
        _ = self.view
        self.editors.append(self.makeEditor())
        self.activate(self.editors.count - 1)
    }

    /// Closes the tab, which saves its note; the tab to its right, else to its left, becomes active.
    @discardableResult
    internal func closeTab(at index: Int) -> Task<Void, Never> {
        _ = self.view
        let editor = self.editors.remove(at: index)
        let closing = editor.show(nil)
        editor.view.removeFromSuperview()
        if self.editors.isEmpty == true {
            self.activeIndex = nil
            self.refresh()
            self.onActivate(nil)
        }
        else if let active = self.activeIndex {
            self.activate(min(active > index ? active - 1 : active, self.editors.count - 1))
        }
        return closing
    }

    /// Closes the tab of a note that is being deleted, if it has one, and takes the note out of every history.
    @discardableResult
    internal func closeDeleted(_ url: URL) -> Task<Void, Never>? {
        self.forget(url.standardizedFileURL)
        return self.editors.firstIndex { $0.requestedURL == url.standardizedFileURL }.map { self.closeTab(at: $0) }
    }

    /// Closes the active tab; nothing without tabs.
    @discardableResult
    internal func closeActiveTab() -> Task<Void, Never>? {
        return self.activeIndex.map { self.closeTab(at: $0) }
    }

    /// Closes every tab, as when the notes folder changes.
    internal func closeAll() async -> Void {
        _ = self.view
        while self.editors.isEmpty == false {
            await self.closeTab(at: self.editors.count - 1).value
        }
    }

    /// Activates the tab after or before the active one, wrapping around.
    internal func activate(offset: Int) -> Void {
        _ = self.view
        if let active = self.activeIndex {
            self.activate((active + offset + self.editors.count) % self.editors.count)
        }
    }

    internal func activate(_ index: Int) -> Void {
        let editor = self.editors[index]
        if let active = self.activeIndex, self.editors.indices.contains(active) == true, self.editors[active] !== editor {
            self.editors[active].view.removeFromSuperview()
        }
        self.activeIndex = index
        if editor.view.superview !== self.view {
            editor.view.frame = self.view.bounds
            editor.view.autoresizingMask = [.width, .height]
            self.view.addSubview(editor.view)
        }
        self.view.window?.makeFirstResponder(editor.textView)
        self.refresh()
        self.onActivate(editor.requestedURL)
    }

    private func refreshing(after task: Task<Void, Never>) -> Task<Void, Never> {
        self.refresh()
        return Task {
            await task.value
            self.refresh()
        }
    }

    /// Shows every tab's title and which one is active, and reports the change.
    internal func refresh() -> Void {
        self.tabBar.show(self.editors.map { $0.noteTitle ?? String(localized: "New Tab") }, active: self.activeIndex)
        self.showHistory()
        self.onChange()
    }

    /// The editor of the tab with this note.
    internal func editor(of url: URL) -> NoteEditorController? {
        return self.editors.first { $0.url == url }
    }

    /// Finishes the names that are being typed, as before the user saves.
    internal func finishMentions() -> Void {
        for editor in self.editors {
            editor.finishMentions()
        }
    }

    /// Whether nothing can be changed in any tab, also in one that opens now.
    internal var isFrozen = false {
        didSet {
            for editor in self.editors {
                editor.isFrozen = self.isFrozen
            }
        }
    }

    // MARK: - Following the library

    /// The tab of the note the event is about follows the library; a note removed from disk closes its tab. Other notes, such as every
    /// note of the folder during a scan, change nothing here.
    internal func handle(_ event: LibraryEvent) -> Void {
        if case .removed(let url) = event {
            self.forget(url)
        }
        guard let index = self.editors.firstIndex(where: { $0.requestedURL == event.url }) else {
            return
        }
        _ = self.view
        if case .removed = event {
            self.closeTab(at: index)
        }
        else {
            self.editors[index].handle(event)
            self.refresh()
        }
    }

    /// Restyles every tab after the Typography settings changed.
    internal func apply(_ settings: TypographySettings) -> Void {
        _ = self.view
        self.settings = settings
        for editor in self.editors {
            editor.apply(settings)
        }
    }
}
