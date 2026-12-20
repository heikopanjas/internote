import AppKit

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
    internal let capture: CaptureController
    /// True once a notes folder is available and the app is running normally.
    internal private(set) var isStarted = false
    internal private(set) var library: NotesLibrary?
    /// Keeps the SQLite index in step with the library; nil when the index can't be opened.
    internal private(set) var indexer: NoteIndexer?
    /// The latest library switch: shutting down the old library, then starting the new one.
    internal private(set) var libraryTask: Task<Void, Never>?

    internal init(environment: AppEnvironment) {
        self.environment = environment
        self.notesFolder = NotesFolder(preferences: environment.preferences)
        self.welcomeWindow = WelcomeWindowController(
            notesFolder: self.notesFolder, chooser: environment.folderChooser, application: environment.application,
            terminator: environment.terminator)
        self.mainWindow = MainWindowController()
        let general = GeneralSettingsViewController(notesFolder: self.notesFolder, chooser: environment.folderChooser)
        self.settingsWindow = SettingsWindowController(panes: [general], application: environment.application)
        self.capture = CaptureController(preferences: environment.preferences, screens: environment.screens)
        super.init()
        // The delegate owns the capture controller, so it outlives every call of these closures.
        self.capture.suggestions = { [unowned self] in
            return await self.captureSuggestions()
        }
        self.capture.onSave = { [unowned self] draft in
            return await self.createNote(from: draft)
        }
        self.welcomeWindow.onFolderChosen = { [weak self] folder in
            self?.start(in: folder)
        }
        general.onFolderChange = { [weak self] folder in
            self?.openLibrary(in: folder)
        }
        self.mainWindow.onClose = { [weak self] in
            self?.saveNotes(nil)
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

    /// The app keeps running without windows, so the capture shortcut keeps working.
    internal func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    /// Quitting waits until every note with unsaved edits is saved.
    internal func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let library = self.library else {
            return .terminateNow
        }
        let terminator = self.environment.terminator
        let indexer = self.indexer
        Task {
            await library.shutDown()
            await indexer?.shutDown()
            terminator.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    internal func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        return self.isStarted
    }

    private func start(in folder: URL) -> Void {
        self.isStarted = true
        self.environment.shortcuts.onKeyDown(.capture) { [weak self] in
            self?.capture.show()
        }
        self.environment.application.activate()
        self.mainWindow.show()
        self.openLibrary(in: folder)
    }

    /// Shuts the running library down, saving its notes, and starts one for `folder` with a fresh index. At launch the
    /// existing index is kept; the first scan skips unchanged notes and reconciling drops notes that are gone.
    private func openLibrary(in folder: URL) -> Void {
        let previous = self.library
        let library = NotesLibrary(folder: folder, configuration: self.environment.library)
        self.library = library
        self.mainWindow.showNoteCount(0)
        let indexFile = self.environment.library.indexFile
        let waiting = self.libraryTask
        self.libraryTask = Task {
            await waiting?.value
            await previous?.shutDown()
            await self.indexer?.shutDown()
            let indexer = await Self.openIndex(at: indexFile, discardingExisting: previous != nil).map { NoteIndexer(library: library, store: $0) }
            self.indexer = indexer
            library.onEvent = { [weak self, weak library, weak indexer] event in
                indexer?.handle(event)
                if let self = self, let library = library {
                    self.mainWindow.showNoteCount(library.noteCount)
                }
            }
            await library.start()
            await indexer?.reconcile()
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

    /// Writes a captured draft as a new note in the running library.
    internal func createNote(from draft: CaptureDraft) async -> Bool {
        guard let library = self.library else {
            return false
        }
        let now = self.environment.now()
        let text = NoteTemplate.text(id: self.environment.makeID(), created: now, draft: draft)
        return await library.createNote(text: text, fileName: NoteFileName(date: now, title: draft.title)) != nil
    }

    /// The contexts and tags the index knows, for the capture panel; none without an index.
    internal func captureSuggestions() async -> CaptureSuggestions {
        guard let counts = try? await self.indexer?.store.counts() else {
            return CaptureSuggestions()
        }
        return CaptureSuggestions(contexts: counts.contexts.map(\.name), tags: counts.tags.map(\.name))
    }

    /// Saves every note with unsaved edits.
    @objc internal func saveNotes(_ sender: Any?) -> Void {
        if let library = self.library {
            Task {
                await library.saveAll()
            }
        }
    }

    /// Opens the main window until phase B5 brings the search field.
    @objc internal func find(_ sender: Any?) -> Void {
        self.mainWindow.show()
    }

    @objc internal func showMainWindow(_ sender: Any?) -> Void {
        self.mainWindow.show()
    }

    @objc internal func showSettings(_ sender: Any?) -> Void {
        self.settingsWindow.show()
    }
}
