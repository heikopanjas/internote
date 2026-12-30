import AppKit
import IntertextHost
import IntertextOrg

/// Receives the application's lifecycle events and wires the app's components together.
///
/// Until a notes folder is chosen, only the welcome window is shown and the app's own menu items stay disabled. With a folder, a
/// `NotesLibrary` runs for it; choosing another folder in Settings shuts it down and starts a new one.
@MainActor
internal final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation, AppMenuActions {
    internal let environment: AppEnvironment
    internal let notesFolder: NotesFolder
    internal let welcomeWindow: WelcomeWindowController
    internal let mainWindow: MainWindowController
    internal let settingsWindow: SettingsWindowController
    internal let about: AboutSettingsViewController
    /// The AI models to choose from.
    internal let models: ModelCatalog
    internal let capture: CaptureController
    internal let help: HelpWindowController
    internal let draftKeeper: DraftKeeper
    /// True once a notes folder is available and the app is running normally.
    internal private(set) var isStarted = false
    /// What the window shows and every action works on; nil while the notes folder changes.
    internal private(set) var current: OpenLibrary?
    /// The latest library switch: shutting down the old library, then starting the new one.
    internal private(set) var libraryTask: Task<Void, Never>?
    /// The latest link that was followed or written.
    internal private(set) var linkTask: Task<Void, Never>?
    private var linkCount = 0
    /// The latest message about a version of a note that was kept as a file.
    internal private(set) var displacedTask: Task<Void, Never>?
    /// The names an index had when it was asked last.
    private var knownSuggestions: (store: NoteIndexStore, names: MentionSuggestions)?
    /// The latest attempt to quit. While it runs, nothing can be changed, and another notes folder waits.
    internal private(set) var quitTask: Task<Void, Never>?
    /// How many times a folder was opened, to tell the latest choice.
    private var folderChoices = 0
    /// Set until the first library restored the last session's tabs, and while a folder's tabs close or reopen, so the
    /// tabs saved for the next launch aren't overwritten by the empty tabs of a window still starting.
    private var isRestoringTabs = true

    internal var library: NotesLibrary? {
        return self.current?.library
    }

    internal var indexer: NoteIndexer? {
        return self.current?.indexer
    }

    internal init(environment: AppEnvironment) {
        self.environment = environment
        self.notesFolder = NotesFolder(preferences: environment.preferences)
        self.welcomeWindow = WelcomeWindowController(
            notesFolder: self.notesFolder, chooser: environment.folderChooser, application: environment.application,
            terminator: environment.terminator)
        let settings = environment.preferences.typographySettings
        self.mainWindow = MainWindowController(settings: settings)
        let general = GeneralSettingsViewController(
            notesFolder: self.notesFolder, chooser: environment.folderChooser, preferences: environment.preferences)
        let typography = TypographySettingsViewController(preferences: environment.preferences, fontChooser: environment.fontChooser)
        let paper = PaperSettingsViewController(preferences: environment.preferences)
        let source = SourceSettingsViewController(preferences: environment.preferences)
        self.about = AboutSettingsViewController(info: environment.info, updater: environment.updater, updatesEnabled: environment.updatesEnabled)
        self.models = ModelCatalog(listings: ProviderID.allCases.map { Self.client(for: $0, in: environment) })
        let properties = PropertiesSettingsViewController(preferences: environment.preferences)
        let ai = AISettingsViewController(preferences: environment.preferences, catalog: self.models, keychain: environment.keychain)
        self.settingsWindow = SettingsWindowController(panes: [general, typography, paper, source, properties, ai, self.about], application: environment.application)
        self.capture = CaptureController(screens: environment.screens, settings: settings)
        self.help = HelpWindowController(manual: environment.manual, application: environment.application, settings: settings)
        self.draftKeeper = DraftKeeper(
            file: environment.library.draftFile, keepingIn: RecoveryStore(directory: environment.library.recoveryDirectory).displacedDirectory,
            interval: environment.library.recordInterval)
        super.init()
        self.connectHelp()
        self.connectDraft()
        self.connectLinks()
        // The delegate owns the capture controller and the main window, so it outlives every call of these closures.
        self.capture.suggestions = { [unowned self] in
            return await self.mentionSuggestions()
        }
        self.mainWindow.query.mentionPicker.suggestions = { [unowned self] in
            return await self.mentionSuggestions()
        }
        self.mainWindow.tabs.mentionSuggestions = { [unowned self] in
            return await self.mentionSuggestions()
        }
        self.welcomeWindow.onFolderChosen = { [weak self] folder in
            self?.start(in: folder)
        }
        self.capture.show(hints: environment.preferences.captureHints)
        general.onHintsChange = { [unowned self] in
            self.capture.show(hints: self.environment.preferences.captureHints)
        }
        general.onFolderChange = { [unowned self, unowned general] folder in
            self.openLibrary(in: folder, chosenIn: general)
        }
        self.mainWindow.onClose = { [weak self] in
            self?.saveNotes(nil)
        }
        self.mainWindow.onDelete = { [unowned self] path, version in
            self.deleteNote(path, trashedAt: version)
        }
        self.mainWindow.onPrint = { [unowned self] in
            self.printNote()
        }
        self.mainWindow.onExport = { [unowned self] in
            self.exportNote()
        }
        self.mainWindow.onPutBack = { [unowned self] path in
            self.putBack(path)
        }
        self.mainWindow.onOpenNote = { [unowned self] path, inNewTab in
            if let folder = self.library?.folder {
                self.mainWindow.tabs.open(folder.appending(path: path), inNewTab: inNewTab)
            }
        }
        if let frame = environment.preferences.mainWindowFrame {
            self.mainWindow.restoreFrame(frame)
        }
        self.mainWindow.onFrameChange = { [unowned self] frame in
            self.environment.preferences.mainWindowFrame = frame
        }
        self.mainWindow.tabs.onChange = { [unowned self] in
            self.saveTabs()
            self.mainWindow.properties.reload()
        }
        self.capture.onOpenLink = { [unowned self] destination in
            self.openLink(destination, from: nil)
        }
        self.mainWindow.tabs.onOpenLink = { [unowned self] destination, note, inNewTab in
            self.openLink(destination, from: note, inNewTab: inNewTab)
        }
        typography.onChange = { [unowned self] in
            self.applyTypography()
        }
        self.connectProperties()
        ai.onSharingChange = { [unowned self] in
            self.applyProperties()
        }
        properties.onChange = { [unowned self] in
            self.applyProperties()
        }
        self.connectAIQuery(settings: ai)
        self.mainWindow.aiQuery.apply(settings)
        self.applySource()
        self.applyPaper()
        paper.onChange = { [unowned self] in
            self.applyPaper()
            self.applyTypography()
            self.applySource()
        }
        source.onChange = { [unowned self] in
            self.applySource()
        }
    }

    internal func applicationDidFinishLaunching(_ notification: Notification) -> Void {
        MainMenu.install(in: self.environment.menuHost, actions: self)
        switch self.notesFolder.resolve() {
            case .chosen(let folder):
                self.start(in: folder)
            case .notChosen:
                self.welcomeWindow.show(.firstStart)
            case .missing:
                self.welcomeWindow.show(.folderMissing)
        }
    }

    internal func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if self.isStarted == true {
            self.mainWindow.show()
        }
        else {
            self.welcomeWindow.window.makeKeyAndOrderFront(nil)
        }
        return false
    }

    /// Coming back from another app is when its changes matter, should the folder not be watched.
    internal func applicationDidBecomeActive(_ notification: Notification) -> Void {
        if let library = self.library {
            Task {
                await library.catchUp()
            }
        }
    }

    /// The app keeps running without windows, so the capture shortcut keeps working.
    internal func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    /// Quitting waits for a change of the notes folder and for a note that is being captured, then until the draft of a new note is kept and
    /// every note with unsaved edits is saved, and asks when that fails. A failed capture keeps the app running with its draft. From the
    /// first of these decisions on nothing can be changed, so they still hold when the app is gone; Cancel takes that back.
    internal func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard self.libraryTask != nil else {
            return .terminateNow
        }
        let opening = self.libraryTask
        self.quitTask = Task {
            await opening?.value
            var mayQuit = await self.capture.finishSaving()
            if mayQuit == true, let current = self.current {
                mayQuit = await self.mayGiveUpDraft()
                if mayQuit == true {
                    mayQuit = await self.mayGiveUp(current.library, by: String(localized: "Quit Anyway"))
                }
                if mayQuit == true {
                    await current.shutDown()
                    // The user has to know about a version that was kept before the app is gone.
                    await self.displacedTask?.value
                }
                else {
                    self.capture.isFrozen = false
                }
            }
            self.environment.terminator.reply(toApplicationShouldTerminate: mayQuit)
        }
        return .terminateLater
    }

    /// Saves every note of the library and closes it, and the tabs, for changes. When a note can't be saved, the user decides whether to give
    /// the library up anyway, with a button of this title; otherwise it goes on running.
    private func mayGiveUp(_ library: NotesLibrary, by title: String) async -> Bool {
        let tabs = self.mainWindow.tabs
        tabs.finishMentions()
        tabs.isFrozen = true
        let isClosed = await library.close { unsaved in
            return await self.mayGiveUp(unsaved, of: library, by: title)
        }
        if isClosed == false {
            tabs.isFrozen = false
        }
        return isClosed
    }

    private func mayGiveUp(_ unsaved: [URL: NoteSaveOutcome], of library: NotesLibrary, by title: String) async -> Bool {
        let names = unsaved.keys.map { library.title(of: $0) }
        var details = [unsaved.values.lazy.compactMap(\.reason).first].compactMap(\.self)
        details.append(
            unsaved.values.contains(where: \.isAtRisk) == true
                ? String(localized: "The unsaved text can't be kept elsewhere either and will be lost.")
                : String(localized: "Internote keeps the unsaved text and brings it back the next time it opens this folder."))
        self.mainWindow.show()
        let message = names.count == 1 ? String(localized: "Internote couldn't save “\(names[0])”.") : String(localized: "Internote couldn't save \(names.count) notes.")
        let buttons = [String(localized: "Cancel"), title]
        return await self.environment.alerts.show(message, detail: details.joined(separator: " "), buttons: buttons, in: self.mainWindow.window) == 1
    }

    internal func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(self.checkForUpdates(_:)) {
            return self.environment.updater.canCheckForUpdates
        }
        // The manual needs no notes folder.
        let isForHelp = [#selector(self.find(_:)), #selector(self.closeTab(_:))].contains(menuItem.action) == true && self.help.isInFront() == true
        return self.isStarted == true || isForHelp == true || menuItem.action == #selector(self.showManual(_:))
    }

    /// Checks for an update now. Sparkle shows the result and installs the update; quitting for it saves the notes like any other.
    @objc internal func checkForUpdates(_ sender: Any?) -> Void {
        self.environment.updater.checkForUpdates()
    }

    private func start(in folder: URL) -> Void {
        self.isStarted = true
        self.environment.shortcuts.onKeyDown(.capture) { [weak self] in
            self?.capture.show()
        }
        self.environment.application.activate()
        self.mainWindow.show()
        if let copy = self.draftKeeper.unreadable {
            self.report(
                copy, message: String(localized: "Internote couldn't read the draft of your new note."),
                detail: String(localized: "It kept the file, so you can see what is in it:\n\(copy.path(percentEncoded: false))"))
        }
        self.openLibrary(in: folder)
    }

    /// Shuts the running library down, saving its notes, and starts one for `folder` with a fresh index, unless notes that can't be
    /// saved keep the user in the current folder. At launch the existing index is kept; the first scan skips unchanged notes and
    /// reconciling drops notes that are gone.
    ///
    /// The window, its tabs, and `current` change together, so whatever the window shows belongs to `current`.
    private func openLibrary(in folder: URL, chosenIn settings: GeneralSettingsViewController? = nil) -> Void {
        let waiting = self.libraryTask
        self.folderChoices += 1
        let choice = self.folderChoices
        let quitting = self.quitTask
        self.libraryTask = Task {
            await waiting?.value
            await quitting?.value
            let previous = self.current
            if let previous = previous, await self.mayGiveUp(previous.library, by: String(localized: "Change Folder Anyway")) == false {
                // Another folder chosen while the question showed is stored already and comes next.
                if choice == self.folderChoices {
                    try? self.notesFolder.choose(previous.library.folder)
                    settings?.refresh()
                }
                return
            }
            // At launch the tabs of the last session come back; a new folder starts without tabs.
            let preferences = self.environment.preferences
            let reopened = previous == nil ? (paths: preferences.openNotes, active: preferences.activeNote) : (paths: [], active: nil)
            self.isRestoringTabs = true
            await self.mainWindow.tabs.closeAll()
            self.show(nil)
            self.mainWindow.tabs.isFrozen = false
            await previous?.shutDown()
            let library = NotesLibrary(folder: folder, configuration: self.environment.library)
            let indexer = await Self.openIndex(at: self.environment.library.indexFile, discardingExisting: previous != nil).map { NoteIndexer(library: library, store: $0) }
            indexer?.onChange = { [weak self] in
                self?.mainWindow.scheduleReload()
            }
            library.onEvent = { [weak self, weak indexer] event in
                indexer?.handle(event)
                self?.mainWindow.tabs.handle(event)
                self?.mainWindow.aiQuery.notesChanged()
                self?.reopenUnsavedNote(after: event)
                self?.reportDisplaced(event)
            }
            self.show(OpenLibrary(library: library, indexer: indexer))
            if indexer == nil {
                self.reportMissingIndex()
            }
            await library.start()
            await self.forgetSavedDraft(in: library)
            // Recovered text that no longer fits its file, or can't be written, waits for a decision, which the note's tab asks for.
            let unsettled = library.unsavedNotes
            let urls = reopened.paths.map { library.folder.appending(path: $0) }.filter { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
            await self.mainWindow.tabs.restore(urls, active: reopened.active.map { library.folder.appending(path: $0) })
            for url in unsettled {
                await self.mainWindow.tabs.open(url, inNewTab: true).value
            }
            self.isRestoringTabs = false
            self.saveTabs()
            await indexer?.reconcile()
        }
    }

    /// Makes `current` what the window shows and every action works on.
    private func show(_ current: OpenLibrary?) -> Void {
        self.current = current
        self.mainWindow.tabs.library = current?.library
        self.mainWindow.folder = current?.library.folder
        self.mainWindow.store = current?.indexer?.store
        self.capture.link.store = current?.indexer?.store
        self.mainWindow.aiQuery.notesChanged()
    }

    /// Waits while the notes folder changes, until there is a library that takes changes, or none is on its way anymore.
    private func waitForLibrary() async -> Void {
        while self.library?.isClosed != false, let task = self.libraryTask {
            await task.value
            if task == self.libraryTask {
                return
            }
        }
    }

    /// A note that couldn't be saved when its tab closed gets a tab again, which says why.
    private func reopenUnsavedNote(after event: LibraryEvent) -> Void {
        let tabs = self.mainWindow.tabs
        if case .saveFailed(let url) = event, self.isRestoringTabs == false, self.library?.saveFailures[url] != nil, tabs.openURLs.contains(url) == false {
            tabs.open(url, inNewTab: true)
        }
    }

    /// Says where the version of another app is that lost its place while the note was saved.
    private func reportDisplaced(_ event: LibraryEvent) -> Void {
        guard case .displaced(_, let title, let copy) = event else {
            return
        }
        self.report(
            copy, message: String(localized: "Another app changed “\(title)” while Internote saved it."),
            detail: String(localized: "One version isn't in the note now. Internote kept it as a file:\n\(copy.path(percentEncoded: false))"))
    }

    /// Says that a file was kept, and shows it on request. Several messages come one after the other.
    private func report(_ copy: URL, message: String, detail: String) -> Void {
        let earlier = self.displacedTask
        self.displacedTask = Task {
            await earlier?.value
            self.mainWindow.show()
            let buttons = [String(localized: "OK"), String(localized: "Show in Finder")]
            if await self.environment.alerts.show(message, detail: detail, buttons: buttons, in: self.mainWindow.window) == 1 {
                self.environment.revealer.activateFileViewerSelecting([copy])
            }
        }
    }

    /// Lists and search are empty without the index, which would look as if the notes were gone.
    private func reportMissingIndex() -> Void {
        Task {
            let message = String(localized: "Internote can't list your notes right now.")
            let detail = String(localized: "Its index couldn't be opened, perhaps because another copy of Internote is using it. Your notes are safe. Quit Internote and open it again.")
            _ = await self.environment.alerts.show(message, detail: detail, buttons: [String(localized: "OK")], in: self.mainWindow.window)
        }
    }

    /// Opens the index off the main actor; nil when it can't be opened, in which case the app runs without one.
    @concurrent
    private static func openIndex(at url: URL, discardingExisting: Bool) async -> NoteIndexStore? {
        return try? NoteIndexStore(url: url, discardingExisting: discardingExisting)
    }

    /// Opens the capture panel.
    @objc internal func newNote(_ sender: Any?) -> Void {
        self.capture.show()
    }

    /// Writes a captured draft as a new note in the running library, or in the next one while the notes folder changes.
    @discardableResult
    internal func createNote(from draft: CaptureDraft, id: String? = nil) async -> URL? {
        await self.waitForLibrary()
        guard let library = self.library else {
            return nil
        }
        let now = self.environment.now()
        let text = NoteTemplate.text(id: id ?? self.environment.makeID(), created: now, draft: draft)
        return await library.createNote(text: text, fileName: NoteFileName(date: now, title: draft.name))
    }

    /// The contexts and tags the index knows, for the mention pickers; none without an index, and those of the last time when it can't be read. The Trash isn't offered: choosing it
    /// would delete the note.
    internal func mentionSuggestions() async -> MentionSuggestions {
        guard let store = self.indexer?.store else {
            return MentionSuggestions()
        }
        if let counts = try? await store.counts() {
            let names = MentionSuggestions(contexts: counts.contexts.filter { $0.key != NoteTrash.key }.map(\.name), tags: counts.tags.map(\.name))
            self.knownSuggestions = (store, names)
            return names
        }
        return self.knownSuggestions.flatMap { $0.store === store ? $0.names : nil } ?? MentionSuggestions()
    }

    /// Saves every note with unsaved edits, with a context or a tag that is still being typed.
    @objc internal func saveNotes(_ sender: Any?) -> Void {
        if let library = self.library {
            self.mainWindow.tabs.finishMentions()
            Task {
                await library.saveAll()
            }
        }
    }

    /// Opens the main window with the focus in the search field.
    @objc internal func find(_ sender: Any?) -> Void {
        if self.help.isInFront() == true {
            self.help.find()
        }
        else {
            self.mainWindow.focusSearch()
        }
    }

    /// Brings back the draft of the last session, which the panel shows when it opens, and keeps every change from now on.
    private func connectDraft() -> Void {
        if let draft = self.draftKeeper.restore() {
            self.capture.show(draft)
        }
        self.capture.onSave = { [unowned self] draft in
            let id = self.environment.makeID()
            await self.draftKeeper.startSaving(draft, as: id)
            return await self.createNote(from: draft, id: id) != nil
        }
        self.capture.onSaveEnd = { [unowned self] in
            await self.draftKeeper.finishSaving()
        }
        self.draftKeeper.draft = { [unowned self] in
            return self.capture.draft
        }
        self.capture.onDraftChange = { [unowned self] in
            self.draftKeeper.changed()
        }
    }

    /// Empties the panel when its draft became a note right before the app went away, or the note would be there twice.
    private func forgetSavedDraft(in library: NotesLibrary) async -> Void {
        if self.draftKeeper.isSaved(isKnown: library.isKnownID) == true {
            self.capture.show(CaptureDraft())
            await self.draftKeeper.finishSaving()
        }
    }

    /// Keeps the draft before the app quits, as it is from now on. When that fails, the user decides whether to quit without it.
    private func mayGiveUpDraft() async -> Bool {
        self.capture.cancel()
        self.capture.isFrozen = true
        if await self.draftKeeper.keep() == true {
            return true
        }
        self.mainWindow.show()
        let message = String(localized: "Internote couldn't keep your unsaved new note.")
        let detail = String(localized: "Open the New Note panel and save it, or it will be lost.")
        return await self.environment.alerts.show(message, detail: detail, buttons: [String(localized: "Cancel"), String(localized: "Quit Anyway")], in: self.mainWindow.window) == 1
    }

    private func connectHelp() -> Void {
        if let frame = self.environment.preferences.helpWindowFrame {
            self.help.restoreFrame(frame)
        }
        self.help.onFrameChange = { [unowned self] frame in
            self.environment.preferences.helpWindowFrame = frame
        }
        self.help.onOpenLink = { [unowned self] url in
            self.environment.urlOpener.open(url)
        }
    }

    /// Opens the manual.
    @objc internal func showManual(_ sender: Any?) -> Void {
        self.help.show()
    }

    @objc internal func createPracticeNote(_ sender: Any?) -> Void {
        Task {
            await self.createPracticeNote()
        }
    }

    /// Makes a note to try things out in, one more each time, and opens it in a new tab.
    internal func createPracticeNote() async -> Void {
        self.mainWindow.show()
        if let page = self.environment.manual.page(Manual.practice), let url = await self.createNote(from: CaptureDraft(title: page.title, text: page.body)) {
            await self.mainWindow.tabs.open(url, inNewTab: true).value
        }
        else {
            let message = String(localized: "Internote couldn't create the practice note.")
            _ = await self.environment.alerts.show(message, detail: "", buttons: [String(localized: "OK")], in: self.mainWindow.window)
        }
    }

    /// Opens or closes the popup for structured queries over the main window.
    @objc internal func queryNotes(_ sender: Any?) -> Void {
        self.mainWindow.toggleQuery()
    }

    /// Opens or closes the popup for AI queries over the main window.
    @objc internal func queryAI(_ sender: Any?) -> Void {
        self.mainWindow.toggleAIQuery()
    }

    private func connectProperties() -> Void {
        for popup in [self.mainWindow.properties, self.capture.properties] {
            popup.font = { [unowned self] in
                return self.environment.preferences.propertiesTextSize.pointSize.map(NSFont.systemFont(ofSize:)) ?? self.mainWindow.sidebar.rowFont
            }
        }
        let revealer = self.environment.revealer
        self.mainWindow.properties.onReveal = { url in
            revealer.activateFileViewerSelecting([url])
        }
        self.mainWindow.onSetSharing = { [unowned self] path, sharing in
            self.setSharing(sharing, of: path)
        }
        self.applyProperties()
    }

    /// Follows the settings for properties and for the sharing of unmarked notes, everywhere they show.
    private func applyProperties() -> Void {
        let display = self.environment.preferences.propertiesDisplay
        self.mainWindow.tabs.propertiesDisplay = display
        self.mainWindow.sidebar.showsSharing = self.environment.preferences.showsSidebarLocks
        self.capture.header.propertiesDisplay = display
        for popup in [self.mainWindow.properties, self.capture.properties] {
            popup.propertiesDisplay = display
            popup.reload()
        }
        // The setting for unmarked notes also decides what may be sent.
        self.mainWindow.aiQuery.notesChanged()
    }

    /// Finds the notes for AI queries, with the setting for unmarked notes as it is now; nil without a library.
    private var attachmentCollector: AttachmentCollector? {
        return self.current.map { current in
            return AttachmentCollector(library: current.library, store: current.indexer?.store, standardSharing: self.environment.preferences.standardSharing)
        }
    }

    /// Gives the AI popup what it works with: the open note, the chosen model, the notes, and what happens to an answer.
    private func connectAIQuery(settings: AISettingsViewController) -> Void {
        let popup = self.mainWindow.aiQuery
        popup.mentionPicker.suggestions = self.mainWindow.query.mentionPicker.suggestions
        popup.currentSource = { [weak self] in
            return self?.mainWindow.editor?.aiSource
        }
        popup.title = { [weak self] url in
            return self?.library?.title(of: url) ?? url.lastPathComponent
        }
        let environment = self.environment
        popup.choice = {
            return environment.preferences.modelChoice
        }
        popup.hasKey = { provider in
            do {
                return try KeychainStore(api: environment.keychain, configuration: provider.keychain).readKey() != nil
            }
            catch {
                // The answer will say that the keychain can't be read.
                return true
            }
        }
        popup.onMissingKey = { [weak self, weak settings] in
            self?.settingsWindow.show(settings)
        }
        popup.collect = { [weak self] sources in
            return await self?.attachmentCollector?.attachments(for: sources) ?? AIAttachments()
        }
        popup.answer = { [weak self] query, handlers async throws(AIError) in
            guard self?.attachmentCollector != nil else {
                throw AIError.stopped
            }
            let reader = LinkReader(query: query, notes: self?.attachmentCollector, pages: WebPageReader(web: environment.web))
            reader.allows = handlers.allows
            reader.trusted = { environment.preferences.allowedDomains }
            reader.onReading = handlers.onReading
            reader.onReport = handlers.onReport
            try await AIAgent(client: Self.client(for: query.choice.provider, in: environment), read: reader.read).answer(to: query, onProgress: handlers.onProgress)
        }
        popup.allowedWebsites = {
            return environment.preferences.allowedDomains
        }
        popup.onAlwaysAllow = { [weak settings] website in
            environment.preferences.allowedDomains.append(website)
            settings?.websites.refresh()
        }
        popup.canInsert = { [weak self] in
            return self?.mainWindow.editor?.textView.isEditable == true
        }
        // An answer can't decide about sharing: a model could write that a note is public.
        popup.onInsert = { [weak self] answer in
            self?.mainWindow.editor?.insert(answer: NoteKeywords.removingOwn(from: answer))
        }
        popup.onSave = { [weak self] answer in
            guard let self = self, let url = await self.createNote(from: CaptureDraft(text: NoteKeywords.removingOwn(from: answer))) else {
                return false
            }
            self.mainWindow.tabs.open(url, inNewTab: true)
            return true
        }
        popup.onUnsaved = { [weak self] answer in
            self?.reportUnsaved(answer)
        }
        popup.onOpenLink = { [weak self] destination in
            self?.openLink(destination, from: nil)
        }
    }

    /// An answer that couldn't be saved is nowhere anymore once another question was asked, so the user can still copy it.
    private func reportUnsaved(_ answer: String) -> Void {
        Task {
            let message = String(localized: "Internote couldn't save the answer as a note.")
            let detail = String(localized: "You asked another question meanwhile. Copy the answer to paste it somewhere else.")
            let buttons = [String(localized: "Copy Answer"), String(localized: "Don't Copy")]
            if await self.environment.alerts.show(message, detail: detail, buttons: buttons, in: self.mainWindow.window) == 0 {
                self.mainWindow.aiQuery.copy(answer)
            }
        }
    }

    private static func client(for provider: ProviderID, in environment: AppEnvironment) -> ProviderClient {
        return ProviderClient(api: provider.api, keychain: KeychainStore(api: environment.keychain, configuration: provider.keychain), http: environment.http)
    }

    /// After a sidebar action failed: reloads the sidebar, which may show an older state, and tells the user what the system refused.
    private func show(_ error: any Error, changing url: URL, in library: NotesLibrary) async -> Void {
        self.mainWindow.scheduleReload()
        if let reason = (error as? LibraryError)?.reason {
            let message = String(localized: "Internote couldn't change “\(library.title(of: url))”.")
            _ = await self.environment.alerts.show(message, detail: reason, buttons: [String(localized: "OK")], in: self.mainWindow.window)
        }
    }

    /// Opens a link: links to notes, headings, and other parts of notes in the editor, anything else in its default app. A path is relative to `note`,
    /// the one the link is in; without one, as in the capture panel, to the notes folder, where the note will be. What isn't there gets a message. Only
    /// the latest link is followed, and only while the user is still where it was clicked.
    internal func openLink(_ destination: String, from note: URL?, inNewTab: Bool = false) -> Void {
        guard let library = self.library else {
            return
        }
        let tabs = self.mainWindow.tabs
        let origin = tabs.activeEditor?.requestedURL
        let isCurrent = self.startLink(in: library)
        self.linkTask = Task {
            let target = await NoteLinks(library: library).currentTarget(of: destination, from: note)
            guard isCurrent() == true, tabs.activeEditor?.requestedURL == origin else {
                return
            }
            switch target {
                case .note(let url, let place):
                    await tabs.open(url, inNewTab: inNewTab, isLink: true, target: place).value
                case .partMissing(let url, let name):
                    await tabs.open(url, inNewTab: inNewTab, isLink: true).value
                    self.notice(String(localized: "“\(name)” isn't in this note."))
                case .missing:
                    self.notice(String(localized: "The target of this link isn't in your notes."))
                case .ambiguous:
                    self.notice(String(localized: "Several notes or headings have the ID of this link."))
                case .external(let url):
                    self.environment.urlOpener.open(url)
            }
        }
    }

    /// Counts a link that is followed or written, and returns whether it is still the latest one, in the same library.
    private func startLink(in library: NotesLibrary) -> () -> Bool {
        self.linkCount += 1
        let number = self.linkCount
        return { [unowned self] in
            return number == self.linkCount && self.library === library
        }
    }

    /// Lets ⌘L in notes and in the New Note panel find headings, and writes the links that are chosen.
    private func connectLinks() -> Void {
        for popup in [self.mainWindow.link, self.capture.link] {
            popup.headings = { [unowned self] path in
                return self.library.map { $0.headings(of: $0.folder.appending(path: path)) } ?? []
            }
        }
        self.mainWindow.link.onChoose = { [unowned self] choice in
            if let editor = self.mainWindow.editor {
                let note = editor.url
                self.insertLink(to: choice, into: editor.textView, from: note, in: self.mainWindow.window) { editor.url == note }
            }
        }
        self.capture.link.onChoose = { [unowned self] choice in
            let draft = self.capture.draft
            self.insertLink(to: choice, into: self.capture.textView, from: nil, in: self.capture.panel) { self.capture.draft == draft }
        }
    }

    /// Writes a link into a text. A heading gets its ID first, so there is never a link that leads nowhere, but only when the link can be written. It goes
    /// where it was asked for or, when `isSameText` says that the view shows another text by now, or that one has changed, nowhere.
    private func insertLink(to choice: LinkChoice, into textView: MarkupTextView, from note: URL?, in window: NSWindow, isSameText: @escaping () -> Bool) -> Void {
        guard let library = self.library, let link = textView.pendingLink(title: choice.title) else {
            NSSound.beep()
            return
        }
        let isCurrent = self.startLink(in: library)
        self.linkTask = Task {
            do {
                let target = try await self.target(of: choice, from: note, in: library)
                if isCurrent() == false || isSameText() == false || textView.insert(link, to: target) == false {
                    NSSound.beep()
                }
            }
            catch {
                let detail = (error as? LibraryError)?.reason ?? String(localized: "The note has changed. Try again.")
                _ = await self.environment.alerts.show(String(localized: "Internote couldn't make this link."), detail: detail, buttons: [String(localized: "OK")], in: window)
            }
        }
    }

    private func target(of choice: LinkChoice, from note: URL?, in library: NotesLibrary) async throws -> String {
        switch choice {
            case .address(let address):
                return address
            case .note(let found):
                let url = library.folder.appending(path: found.path)
                guard let target = library.linkTarget(to: url, from: note) else {
                    throw LibraryError.unknownNote(url)
                }
                return target
            case .heading(let heading, let found):
                let url = library.folder.appending(path: found.path).standardizedFileURL
                let id = try await library.makeID(for: heading, in: url)
                // A note that is open shows the source without the ID until now, and a link in the same note is only written into the latest.
                self.mainWindow.tabs.editor(of: url)?.followSource()
                return OrgLinkEscape.escaped(NoteLinks.idPrefix + id)
        }
    }

    /// Shows a message over the active note; without one there is only the sound.
    private func notice(_ message: String) -> Void {
        guard let editor = self.mainWindow.editor else {
            NSSound.beep()
            return
        }
        editor.notice.show(message)
    }

    private func applyPaper() -> Void {
        let paper = self.environment.preferences.paperSettings
        self.mainWindow.paper = paper
        self.capture.apply(paper)
        self.help.apply(paper)
    }

    /// Gives the editor and the capture panel the Source settings.
    private func applySource() -> Void {
        let settings = self.environment.preferences.sourceSettings
        self.mainWindow.tabs.sourceSettings = settings
        self.capture.apply(source: settings)
    }

    /// Restyles the editor and the capture panel after the Typography settings changed.
    private func applyTypography() -> Void {
        let settings = self.environment.preferences.typographySettings
        self.mainWindow.tabs.apply(settings)
        self.capture.apply(settings)
        self.mainWindow.aiQuery.apply(settings)
        self.help.apply(settings)
        self.mainWindow.scheduleReload()
    }

    /// Deletes a note: it goes into the Trash context, or, when its row says that it is there already, its file goes to the system's Trash, as long as it
    /// is still at the version of that row. Its tab closes, and the index change refreshes the sidebar; a failed deletion reloads it.
    @discardableResult
    internal func deleteNote(_ path: String, trashedAt version: DiskVersion? = nil) -> Task<Void, Never>? {
        guard let library = self.library else {
            return nil
        }
        let url = library.folder.appending(path: path)
        return Task {
            do {
                if let version = version {
                    // An open note whose file disappears counts as unsaved and would be written again, so it is closed first.
                    await self.mainWindow.closeDeletedNote(at: url)?.value
                    try await library.recycle(url, at: version, with: self.environment.recycler)
                }
                else {
                    try await library.setTrashed(true, in: url)
                    self.mainWindow.closeDeletedNote(at: url)
                }
            }
            catch {
                await self.show(error, changing: url, in: library)
            }
        }
    }

    /// Takes a note out of the Trash context; a failure reloads the sidebar.
    @discardableResult
    internal func putBack(_ path: String) -> Task<Void, Never>? {
        guard let library = self.library else {
            return nil
        }
        let url = library.folder.appending(path: path)
        return Task {
            do {
                try await library.setTrashed(false, in: url)
            }
            catch {
                await self.show(error, changing: url, in: library)
            }
        }
    }

    /// Gives a note of the sidebar this sharing, or takes its own away for nil. An open note is changed in its tab, where the change can be
    /// undone.
    @discardableResult
    internal func setSharing(_ sharing: NoteSharing?, of path: String) -> Task<Void, Never>? {
        guard let library = self.library else {
            return nil
        }
        let url = library.folder.appending(path: path)
        return Task {
            do {
                if let editor = self.mainWindow.tabs.editors.first(where: { $0.url == url && $0.canEditHeader == true }) {
                    editor.set(sharing: sharing)
                    await library.save(url)
                }
                else {
                    try await library.setSharing(sharing, in: url)
                }
            }
            catch {
                await self.show(error, changing: url, in: library)
            }
        }
    }

    // MARK: - Paper

    /// Prints the active tab's note with the system's dialog.
    @discardableResult
    internal func printNote() -> Task<Void, Never> {
        return Task {
            if let note = await self.noteForPaper(action: String(localized: "Print")) {
                self.environment.printer.print(note, in: self.mainWindow.window)
            }
        }
    }

    /// Saves the active tab's note as a PDF where the user wants it, on the paper of the last print.
    @discardableResult
    internal func exportNote() -> Task<Void, Never> {
        return Task {
            let window = self.mainWindow.window
            guard let note = await self.noteForPaper(action: String(localized: "Export")), let url = await self.environment.pdfChooser.chooseFile(named: note.name, for: window) else {
                return
            }
            do {
                try NotePages(note: note, paper: self.environment.printer.paper).pdf().write(to: url, options: .atomic)
            }
            catch {
                let message = String(localized: "Internote couldn't save “\(url.lastPathComponent)”.")
                _ = await self.environment.alerts.show(message, detail: error.localizedDescription, buttons: [String(localized: "OK")], in: window)
            }
        }
    }

    /// The active tab's note as it is now; nil without one, and when it is private and the user decides against it.
    private func noteForPaper(action: String) async -> PrintedNote? {
        let editor = self.mainWindow.editor
        editor?.finishMentions()
        guard let url = editor?.url, let note = await editor?.printedNote() else {
            return nil
        }
        // While the file has another text than the open note, the stricter one counts.
        if await self.library?.current(url)?.sharing(standard: self.environment.preferences.standardSharing) == .private {
            let choice = await self.environment.alerts.show(
                String(localized: "“\(note.name)” is private."), detail: String(localized: "On paper or as a PDF, others can read it."),
                buttons: [String(localized: "Cancel"), action], in: self.mainWindow.window)
            guard choice == 1 else {
                return nil
            }
        }
        return note
    }

    /// Remembers the open tabs for the next launch, by path in the notes folder; not while the tabs of a folder are being
    /// closed or restored.
    private func saveTabs() -> Void {
        guard self.isRestoringTabs == false else {
            return
        }
        let tabs = self.mainWindow.tabs
        let preferences = self.environment.preferences
        let open = tabs.openURLs.compactMap { self.mainWindow.path(of: $0) }
        // An empty tab isn't kept, so while one is active no note is.
        let active = tabs.activeEditor?.requestedURL.flatMap { self.mainWindow.path(of: $0) }
        if open != preferences.openNotes || active != preferences.activeNote {
            preferences.openNotes = open
            preferences.activeNote = active
        }
    }

    /// Close Tab in a window without tabs closes the window.
    @objc internal func closeTab(_ sender: Any?) -> Void {
        NSApplication.shared.keyWindow?.performClose(sender)
    }

    @objc internal func showMainWindow(_ sender: Any?) -> Void {
        self.mainWindow.show()
    }

    @objc internal func showSettings(_ sender: Any?) -> Void {
        self.settingsWindow.show()
    }

    /// Which parts the Fonts window shows: no colors and lines, which notes don't take from it. It asks the responder chain, which ends
    /// here, and not the object its changes go to.
    @objc internal func validModesForFontPanel(_ fontPanel: NSFontPanel) -> NSFontPanel.ModeMask {
        return [.collection, .face, .size]
    }

    /// Opens the Settings window on the About tab.
    @objc internal func showAbout(_ sender: Any?) -> Void {
        self.settingsWindow.show(self.about)
    }
}
