import AppKit

@testable import Internote

/// An app environment built entirely from doubles, with handles on each of them.
@MainActor
final class TestEnvironment {
    let store = KeyValueStoreDouble()
    let application = ActivationSpy()
    let menuHost = MenuHostSpy()
    let terminator = TerminatorSpy()
    let panel = FolderPanelStub()
    let folders: TemporaryFolder
    let recovery: TemporaryFolder

    lazy var preferences = Preferences(store: self.store)

    init() throws {
        self.folders = try TemporaryFolder()
        self.recovery = try TemporaryFolder()
    }

    /// Replaces the index file, such as with a path that can't be created.
    var indexFile: URL?

    /// Short delays, so tests wait milliseconds instead of seconds.
    var library: LibraryConfiguration {
        var configuration = LibraryConfiguration.testing(recovery: self.recovery.url)
        configuration.indexFile = self.indexFile ?? configuration.indexFile
        return configuration
    }

    var environment: AppEnvironment {
        return AppEnvironment(
            preferences: self.preferences, application: self.application, menuHost: self.menuHost, terminator: self.terminator,
            folderChooser: self.panel.chooser, library: self.library)
    }

    var notesFolder: NotesFolder {
        return NotesFolder(preferences: self.preferences)
    }

    /// Creates a folder and stores it as the notes folder.
    @discardableResult
    func chooseNotesFolder(_ name: String = "Notes") throws -> URL {
        let folder = try self.folders.makeFolder(name)
        try self.notesFolder.choose(folder)
        return folder
    }

    func makeGeneralSettings() -> GeneralSettingsViewController {
        return GeneralSettingsViewController(notesFolder: self.notesFolder, chooser: self.panel.chooser)
    }

    func makeWelcomeWindow() -> WelcomeWindowController {
        return WelcomeWindowController(
            notesFolder: self.notesFolder, chooser: self.panel.chooser, application: self.application, terminator: self.terminator)
    }
}
