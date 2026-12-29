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
    let shortcuts = ShortcutRegistrySpy()
    let recycler = RecyclerSpy()
    let revealer = RevealerSpy()
    let urlOpener = URLOpenerSpy()
    let alerts = AlertSpy()
    let printer = PrinterSpy()
    let savePanel = SavePanelStub()
    let updater = UpdaterSpy()
    let fontChooser = FontChooserStub()
    var keychain = KeychainDouble()
    var http = HTTPClientStub(.failure)
    var web = WebStub()
    var screens = ScreenLocatorStub(visibleFrame: NSRect(x: 0, y: 0, width: 1200, height: 900))
    /// 2026-12-20 15:27:00 in the current time zone.
    static let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 15, minute: 27)) ?? Date()
    static let noteID = "3b6f0c2e-9a41-4d7b-8c15-2e7f4a9b6d10"
    static let info = AppInfo(name: "Internote", version: "1.2.0", build: "42", copyright: "Copyright © Heiko Panjas")
    let folders: TemporaryFolder
    let recovery: TemporaryFolder

    lazy var preferences = Preferences(store: self.store)

    init() throws {
        self.folders = try TemporaryFolder()
        self.recovery = try TemporaryFolder()
    }

    /// Replaces the index file, such as with a path that can't be created.
    var indexFile: URL?

    /// How files get into the place of notes, such as with another app that writes at the same time.
    var libraryMoves = FileMoves.live

    /// Whether changes in the notes folder can be watched.
    var isWatchingPossible = true

    /// Short delays, so tests wait milliseconds instead of seconds.
    var library: LibraryConfiguration {
        var configuration = LibraryConfiguration.testing(recovery: self.recovery.url)
        configuration.indexFile = self.indexFile ?? configuration.indexFile
        configuration.moves = self.libraryMoves
        if self.isWatchingPossible == false {
            configuration.makeWatcher = { FileWatcher(folder: $0, latency: $1, start: { _ in false }) }
        }
        return configuration
    }

    var environment: AppEnvironment {
        return AppEnvironment(
            preferences: self.preferences, application: self.application, menuHost: self.menuHost, terminator: self.terminator,
            folderChooser: self.panel.chooser, library: self.library, shortcuts: self.shortcuts.registry, screens: self.screens, recycler: self.recycler,
            revealer: self.revealer, urlOpener: self.urlOpener, alerts: self.alerts, printer: self.printer, pdfChooser: self.savePanel.chooser, updater: self.updater,
            updatesEnabled: true, info: Self.info, manual: .live, fontChooser: self.fontChooser,
            keychain: self.keychain.api, http: self.http, web: self.web,
            now: { Self.now },
            makeID: { Self.noteID })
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
        return GeneralSettingsViewController(
            notesFolder: self.notesFolder, chooser: self.panel.chooser, preferences: self.preferences)
    }

    func makeWelcomeWindow() -> WelcomeWindowController {
        return WelcomeWindowController(
            notesFolder: self.notesFolder, chooser: self.panel.chooser, application: self.application, terminator: self.terminator)
    }
}
