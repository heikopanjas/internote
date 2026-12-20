import AppKit
import Testing

@testable import Internote

@MainActor
struct WelcomeWindowControllerTests {
    let test: TestEnvironment
    let welcome: WelcomeWindowController
    var chosenCount = 0

    init() throws {
        self.test = try TestEnvironment()
        self.welcome = self.test.makeWelcomeWindow()
    }

    @Test func showOpensTheWindowInFront() {
        defer { self.welcome.window.orderOut(nil) }
        self.welcome.show(.firstStart)
        #expect(self.welcome.window.isVisible == true)
        #expect(self.test.application.activationCount == 1)
        #expect(self.welcome.messageLabel.stringValue.contains("in a folder you choose") == true)
        #expect(self.welcome.errorLabel.isHidden == true)
    }

    @Test func missingFolderExplainsWhy() {
        defer { self.welcome.window.orderOut(nil) }
        self.welcome.show(.folderMissing)
        #expect(self.welcome.messageLabel.stringValue.contains("cannot find your notes folder") == true)
    }

    @Test func windowCannotBeClosed() {
        #expect(self.welcome.window.styleMask.contains(.closable) == false)
        #expect(self.welcome.chooseButton.keyEquivalent == "\r")
    }

    @Test func chosenFolderIsStoredAndHidesTheWindow() throws {
        var chosen: [URL] = []
        self.welcome.onFolderChosen = { folder in
            chosen.append(folder)
        }
        self.welcome.show(.firstStart)
        let folder = try self.test.folders.makeFolder("Notes")
        self.test.panel.choose(folder)
        self.welcome.chooseButton.performClick(nil)
        #expect(chosen == [folder])
        #expect(self.welcome.window.isVisible == false)
        #expect(self.test.panel.windows == [self.welcome.window])
        #expect(self.test.notesFolder.resolve() != .notChosen)
    }

    @Test func cancellingKeepsTheWindowOpen() {
        defer { self.welcome.window.orderOut(nil) }
        var chosen = 0
        self.welcome.onFolderChosen = { _ in
            chosen += 1
        }
        self.welcome.show(.firstStart)
        self.welcome.chooseFolder(nil)
        #expect(chosen == 0)
        #expect(self.welcome.window.isVisible == true)
        #expect(self.test.notesFolder.resolve() == .notChosen)
    }

    @Test func unusableFolderShowsAnErrorUntilTheNextShow() {
        defer { self.welcome.window.orderOut(nil) }
        var chosen = 0
        self.welcome.onFolderChosen = { _ in
            chosen += 1
        }
        self.welcome.show(.firstStart)
        self.welcome.useFolder(self.test.folders.url.appending(path: "Nowhere", directoryHint: .isDirectory))
        #expect(chosen == 0)
        #expect(self.welcome.errorLabel.isHidden == false)
        #expect(self.welcome.errorLabel.stringValue.hasPrefix("Internote cannot use this folder") == true)
        #expect(self.welcome.window.isVisible == true)
        self.welcome.show(.firstStart)
        #expect(self.welcome.errorLabel.isHidden == true)
    }

    @Test func quitButtonQuits() {
        self.welcome.quitButton.performClick(nil)
        #expect(self.test.terminator.terminateCount == 1)
    }
}
