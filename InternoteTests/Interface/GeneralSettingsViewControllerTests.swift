import AppKit
import KeyboardShortcuts
import Testing

@testable import Internote

@MainActor
struct GeneralSettingsViewControllerTests {
    let test: TestEnvironment

    init() throws {
        self.test = try TestEnvironment()
    }

    func displayPath(_ url: URL) -> String {
        return (url.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath
    }

    /// Resolves the stored folder the way the pane shows it.
    func storedPath() -> String? {
        guard case .chosen(let url) = self.test.notesFolder.resolve() else {
            return nil
        }
        return self.displayPath(url)
    }

    @Test func paneIsTheGeneralTab() {
        let general = self.test.makeGeneralSettings()
        #expect(general.paneTitle == "General")
        #expect(general.paneSymbolName == "gearshape")
        #expect(GeneralSettingsViewController(coder: NSCoder()) == nil)
    }

    @Test func refreshWaitsForTheView() {
        let general = self.test.makeGeneralSettings()
        general.refresh()
        #expect(general.isViewLoaded == false)
    }

    @Test func showsTheNotesFolderAndTheContext() throws {
        try self.test.chooseNotesFolder()
        self.test.preferences.defaultCaptureContext = "Haushalt"
        let general = self.test.makeGeneralSettings()
        _ = general.view
        #expect(general.folderLabel.stringValue == self.storedPath())
        #expect(general.folderLabel.toolTip == general.folderLabel.stringValue)
        #expect(general.folderErrorLabel.isHidden == true)
        #expect(general.contextField.stringValue == "Haushalt")
        #expect(general.contextField.placeholderString == "Inbox")
        #expect(general.view.subviews(of: KeyboardShortcuts.RecorderCocoa.self).first === general.shortcutRecorder)
    }

    @Test(arguments: [(Data("junk".utf8) as Data?, "The notes folder can no longer be found."), (nil, "No folder chosen")])
    func showsWhyThereIsNoFolder(bookmark: Data?, text: String) {
        self.test.preferences.notesFolderBookmark = bookmark
        let general = self.test.makeGeneralSettings()
        _ = general.view
        #expect(general.folderLabel.stringValue == text)
    }

    @Test func typingStoresTheContext() {
        let general = self.test.makeGeneralSettings()
        _ = general.view
        general.contextField.stringValue = " Arbeit "
        general.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: general.contextField))
        #expect(self.test.preferences.defaultCaptureContext == "Arbeit")
    }

    @Test func changeNeedsTheWindow() {
        let general = self.test.makeGeneralSettings()
        _ = general.view
        general.changeFolder(nil)
        #expect(self.test.panel.windows.isEmpty == true)
    }

    @Test func changeStoresTheChosenFolder() throws {
        try self.test.chooseNotesFolder("Old")
        let general = self.test.makeGeneralSettings()
        let window = NSWindow(contentViewController: general)
        let folder = try self.test.folders.makeFolder("New")
        var changes: [URL] = []
        general.onFolderChange = { changes.append($0) }
        self.test.panel.choose(folder)
        general.changeFolderButton.performClick(nil)
        #expect(changes == [folder])
        #expect(self.test.panel.windows == [window])
        #expect(general.folderLabel.stringValue == self.storedPath())
        #expect(general.folderLabel.stringValue.hasSuffix("/New") == true)
    }

    @Test func cancellingKeepsTheFolder() throws {
        try self.test.chooseNotesFolder("Old")
        let general = self.test.makeGeneralSettings()
        _ = NSWindow(contentViewController: general)
        general.changeFolder(nil)
        #expect(general.folderLabel.stringValue.hasSuffix("/Old") == true)
    }

    @Test func unusableFolderShowsAnErrorUntilAFolderWorks() throws {
        try self.test.chooseNotesFolder("Old")
        let general = self.test.makeGeneralSettings()
        _ = general.view
        general.useFolder(self.test.folders.url.appending(path: "Nowhere", directoryHint: .isDirectory))
        #expect(general.folderErrorLabel.isHidden == false)
        #expect(general.folderErrorLabel.stringValue.hasPrefix("Internote cannot use this folder") == true)
        #expect(general.folderLabel.stringValue.hasSuffix("/Old") == true)
        general.useFolder(try self.test.folders.makeFolder("New"))
        #expect(general.folderErrorLabel.isHidden == true)
        #expect(general.folderLabel.stringValue.hasSuffix("/New") == true)
    }
}
