import AppKit

/// Receives the application's lifecycle events and wires the app's components together.
///
/// Until a notes folder is chosen, only the welcome window is shown and the app's own menu items stay disabled.
@MainActor
internal final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation, AppMenuActions {
    internal let environment: AppEnvironment
    internal let notesFolder: NotesFolder
    internal let welcomeWindow: WelcomeWindowController
    internal let mainWindow: MainWindowController
    internal let settingsWindow: SettingsWindowController
    /// True once a notes folder is available and the app is running normally.
    internal private(set) var isStarted = false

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
        self.welcomeWindow.onFolderChosen = { [weak self] in
            self?.start()
        }
    }

    internal func applicationDidFinishLaunching(_ notification: Notification) -> Void {
        MainMenu.install(in: self.environment.menuHost, actions: self)
        switch self.notesFolder.resolve() {
            case .chosen:
                self.start()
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

    internal func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        return self.isStarted
    }

    private func start() -> Void {
        self.isStarted = true
        self.environment.application.activate()
        self.mainWindow.show()
    }

    /// Opens the main window until phase B4 brings the capture panel.
    @objc internal func newNote(_ sender: Any?) -> Void {
        self.mainWindow.show()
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
