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
    /// True once a notes folder is available and the app is running normally.
    internal private(set) var isStarted = false
    internal private(set) var library: NotesLibrary?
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
        super.init()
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
        Task {
            await library.shutDown()
            terminator.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    internal func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        return self.isStarted
    }

    private func start(in folder: URL) -> Void {
        self.isStarted = true
        self.environment.application.activate()
        self.mainWindow.show()
        self.openLibrary(in: folder)
    }

    /// Shuts the running library down, saving its notes, and starts one for `folder`.
    private func openLibrary(in folder: URL) -> Void {
        let previous = self.library
        let library = NotesLibrary(folder: folder, configuration: self.environment.library)
        library.onEvent = { [weak self, weak library] _ in
            if let self = self, let library = library {
                self.mainWindow.showNoteCount(library.noteCount)
            }
        }
        self.library = library
        self.mainWindow.showNoteCount(0)
        let waiting = self.libraryTask
        self.libraryTask = Task {
            await waiting?.value
            await previous?.shutDown()
            await library.start()
        }
    }

    /// Opens the main window until phase B4 brings the capture panel.
    @objc internal func newNote(_ sender: Any?) -> Void {
        self.mainWindow.show()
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
