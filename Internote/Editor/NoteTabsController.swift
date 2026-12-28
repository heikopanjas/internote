import AppKit

/// The open notes, one tab each, and the editor of the active one.
///
/// Every tab has its own `NoteEditorController`, so its text, caret, scroll position, undo history, and conflict banner
/// stay while another tab is active. A note is open in at most one tab: opening it again activates that tab. Without tabs
/// the pane shows a placeholder, and opening a note makes the first tab.
@MainActor
internal final class NoteTabsController: NSViewController {
    internal let tabBar = NoteTabBarView()
    internal let placeholder = NSTextField(labelWithString: String(localized: "No Note Selected"))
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
    /// Opens a link's destination from any tab, with the note the link is in.
    internal var onOpenLink: (String, URL?) -> Void = { _, _ in }
    /// The contexts and tags to offer while typing in any tab.
    internal var mentionSuggestions: () async -> MentionSuggestions = { MentionSuggestions() }
    /// Called with the note of the tab that became active, or nil.
    internal var onActivate: (URL?) -> Void = { _ in }
    /// Called when the open notes or the active tab changed, so they can be restored at the next launch.
    internal var onChange: () -> Void = {}
    private var settings: TypographySettings
    /// The look of the source, for every tab.
    internal var sourceSettings = SourceSettings(fontFamily: SourceSettings.systemMono) {
        didSet {
            for editor in self.editors {
                editor.apply(source: self.sourceSettings)
            }
        }
    }
    /// The sharing of notes without one of their own, for every tab.
    internal var standardSharing = NoteSharing.protected {
        didSet {
            for editor in self.editors {
                editor.standardSharing = self.standardSharing
            }
        }
    }
    /// The tab the last open replaced the note of, the note it showed before, and when: the first click of a double-click
    /// opens the note in the active tab, so the second gives that tab its note back and opens a new one.
    private var lastReplacement: (editor: NoteEditorController, previous: URL?, time: ContinuousClock.Instant)?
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
        let view = NSView()
        self.placeholder.font = NSFont.systemFont(ofSize: 20)
        self.placeholder.textColor = .tertiaryLabelColor
        self.placeholder.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(self.placeholder)
        NSLayoutConstraint.activate([
            self.placeholder.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            self.placeholder.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
        self.view = view
        self.tabBar.onSelect = { [weak self] index in
            self?.activate(index)
        }
        self.tabBar.onClose = { [weak self] index in
            self?.closeTab(at: index)
        }
        self.refresh()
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
        editor.standardSharing = self.standardSharing
        editor.onOpenLink = { [weak self, weak editor] destination in
            self?.onOpenLink(destination, editor?.url)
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
    @discardableResult
    internal func open(_ url: URL, inNewTab: Bool = false) -> Task<Void, Never> {
        _ = self.view
        let url = url.standardizedFileURL
        let replacement = self.lastReplacement
        self.lastReplacement = nil
        if inNewTab == true, let replacement = replacement, replacement.editor === self.activeEditor, replacement.editor.requestedURL == url,
            self.now() - replacement.time < self.replacementWindow
        {
            if let previous = replacement.previous {
                replacement.editor.show(previous)
            }
            else {
                // The tab was empty: the note stays in it, which is a new tab already.
                return self.refreshing(after: replacement.editor.show(url))
            }
        }
        if let index = self.editors.firstIndex(where: { $0.requestedURL == url }) {
            self.activate(index)
            return self.refreshing(after: self.editors[index].show(url))
        }
        let target: Int
        if let active = self.activeIndex, inNewTab == false {
            target = active
            self.lastReplacement = (self.editors[active], self.editors[active].requestedURL, self.now())
        }
        else {
            self.editors.append(self.makeEditor())
            target = self.editors.count - 1
            self.activate(target)
        }
        return self.refreshing(after: self.editors[target].show(url))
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

    /// Closes the note's tab, if it has one.
    @discardableResult
    internal func close(_ url: URL) -> Task<Void, Never>? {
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

    /// Shows every tab's title and which one is active, or the placeholder without tabs, and reports the change.
    internal func refresh() -> Void {
        self.placeholder.isHidden = self.editors.isEmpty == false
        self.tabBar.show(self.editors.map { $0.noteTitle ?? String(localized: "New Tab") }, active: self.activeIndex)
        self.onChange()
    }

    /// Finishes the names that are being typed, as before the user saves.
    internal func finishMentions() -> Void {
        for editor in self.editors {
            editor.finishMentions()
        }
    }

    /// Lets nothing be typed in any tab anymore.
    internal func freeze() -> Void {
        for editor in self.editors {
            editor.freeze()
        }
    }

    // MARK: - Following the library

    /// The tab of the note the event is about follows the library; a note removed from disk closes its tab. Other notes, such as every
    /// note of the folder during a scan, change nothing here.
    internal func handle(_ event: LibraryEvent) -> Void {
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
