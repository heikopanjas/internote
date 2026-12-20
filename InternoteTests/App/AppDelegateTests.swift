import AppKit
import Testing

@testable import Internote

@MainActor
struct AppDelegateTests {
    let test: TestEnvironment
    static let launchNotification = Notification(name: NSApplication.didFinishLaunchingNotification)

    init() throws {
        self.test = try TestEnvironment()
    }

    func launch() -> AppDelegate {
        let delegate = AppDelegate(environment: self.test.environment)
        delegate.applicationDidFinishLaunching(Self.launchNotification)
        return delegate
    }

    func close(_ delegate: AppDelegate) {
        delegate.welcomeWindow.window.orderOut(nil)
        delegate.mainWindow.window.close()
        delegate.settingsWindow.window.close()
    }

    @Test func hostApplicationUsesAppDelegate() {
        #expect(NSApplication.shared.delegate is AppDelegate)
    }

    @Test func firstStartShowsOnlyTheWelcomeWindow() {
        let delegate = self.launch()
        defer { self.close(delegate) }
        #expect(delegate.welcomeWindow.window.isVisible == true)
        #expect(delegate.welcomeWindow.messageLabel.stringValue.contains("in a folder you choose") == true)
        #expect(delegate.mainWindow.window.isVisible == false)
        #expect(delegate.isStarted == false)
        #expect(self.test.menuHost.mainMenu?.items.isEmpty == false)
    }

    @Test func unresolvableFolderShowsTheWelcomeWindowAgain() {
        self.test.preferences.notesFolderBookmark = Data("gone".utf8)
        let delegate = self.launch()
        defer { self.close(delegate) }
        #expect(delegate.welcomeWindow.window.isVisible == true)
        #expect(delegate.welcomeWindow.messageLabel.stringValue.contains("cannot find your notes folder") == true)
        #expect(delegate.mainWindow.window.isVisible == false)
        #expect(delegate.isStarted == false)
    }

    @Test func chosenFolderOpensTheMainWindow() throws {
        try self.test.chooseNotesFolder()
        let delegate = self.launch()
        defer { self.close(delegate) }
        #expect(delegate.mainWindow.window.isVisible == true)
        #expect(delegate.welcomeWindow.window.isVisible == false)
        #expect(delegate.isStarted == true)
        #expect(self.test.application.activationCount == 1)
    }

    @Test func choosingAFolderInTheWelcomeWindowStartsTheApp() throws {
        let delegate = self.launch()
        defer { self.close(delegate) }
        self.test.panel.choose(try self.test.folders.makeFolder("Notes"))
        delegate.welcomeWindow.chooseFolder(nil)
        #expect(delegate.isStarted == true)
        #expect(delegate.mainWindow.window.isVisible == true)
        #expect(delegate.welcomeWindow.window.isVisible == false)
    }

    @Test func menuItemsStayDisabledUntilAFolderIsChosen() throws {
        let item = NSMenuItem(title: "New Note", action: #selector(AppDelegate.newNote(_:)), keyEquivalent: "n")
        let waiting = self.launch()
        defer { self.close(waiting) }
        #expect(waiting.validateMenuItem(item) == false)
        try self.test.chooseNotesFolder()
        let started = self.launch()
        defer { self.close(started) }
        #expect(started.validateMenuItem(item) == true)
    }

    @Test func reopeningBeforeAFolderIsChosenShowsTheWelcomeWindow() {
        let delegate = self.launch()
        defer { self.close(delegate) }
        delegate.welcomeWindow.window.orderOut(nil)
        #expect(delegate.applicationShouldHandleReopen(NSApplication.shared, hasVisibleWindows: false) == false)
        #expect(delegate.welcomeWindow.window.isVisible == true)
        #expect(delegate.mainWindow.window.isVisible == false)
    }

    @Test func reopeningAfterStartShowsTheMainWindow() throws {
        try self.test.chooseNotesFolder()
        let delegate = self.launch()
        defer { self.close(delegate) }
        delegate.mainWindow.window.close()
        #expect(delegate.applicationShouldHandleReopen(NSApplication.shared, hasVisibleWindows: false) == false)
        #expect(delegate.mainWindow.window.isVisible == true)
    }

    @Test func closingTheLastWindowKeepsTheAppRunning() {
        let delegate = self.launch()
        defer { self.close(delegate) }
        #expect(delegate.applicationShouldTerminateAfterLastWindowClosed(NSApplication.shared) == false)
    }

    @Test(arguments: [#selector(AppDelegate.newNote(_:)), #selector(AppDelegate.find(_:)), #selector(AppDelegate.showMainWindow(_:))])
    func windowActionsShowTheMainWindow(action: Selector) throws {
        try self.test.chooseNotesFolder()
        let delegate = self.launch()
        defer { self.close(delegate) }
        delegate.mainWindow.window.close()
        _ = NSApplication.shared.sendAction(action, to: delegate, from: nil)
        #expect(delegate.mainWindow.window.isVisible == true)
    }

    @Test func showSettingsOpensTheSettingsWindow() throws {
        try self.test.chooseNotesFolder()
        let delegate = self.launch()
        defer { self.close(delegate) }
        delegate.showSettings(nil)
        #expect(delegate.settingsWindow.window.isVisible == true)
        #expect(delegate.settingsWindow.panes.map(\.paneTitle) == ["General"])
    }
}
