import Foundation
import Testing

@testable import Internote

@MainActor
struct NotesFolderTests {
    let folders: TemporaryFolder
    let preferences = Preferences(store: KeyValueStoreDouble())

    init() throws {
        self.folders = try TemporaryFolder()
    }

    var notesFolder: NotesFolder {
        return NotesFolder(preferences: self.preferences)
    }

    /// Compares folders by their real path, because bookmarks resolve /var to /private/var.
    func realPath(_ state: NotesFolderState) -> String? {
        guard case .chosen(let url) = state else {
            return nil
        }
        return url.resolvingSymlinksInPath().path
    }

    @Test func nothingIsChosenAtFirst() {
        #expect(self.notesFolder.resolve() == .notChosen)
    }

    @Test func chosenFolderResolves() throws {
        let folder = try self.folders.makeFolder("Notes")
        try self.notesFolder.choose(folder)
        #expect(self.realPath(self.notesFolder.resolve()) == folder.resolvingSymlinksInPath().path)
    }

    @Test func renamedFolderIsStillFoundAndItsBookmarkRefreshed() throws {
        let folder = try self.folders.makeFolder("Notes")
        try self.notesFolder.choose(folder)
        let original = self.preferences.notesFolderBookmark
        let renamed = self.folders.url.appending(path: "Renamed Notes", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: folder, to: renamed)

        #expect(self.realPath(self.notesFolder.resolve()) == renamed.resolvingSymlinksInPath().path)
        #expect(self.preferences.notesFolderBookmark != original)
        #expect(self.realPath(self.notesFolder.resolve()) == renamed.resolvingSymlinksInPath().path)
    }

    @Test func deletedFolderIsMissing() throws {
        let folder = try self.folders.makeFolder("Notes")
        try self.notesFolder.choose(folder)
        try FileManager.default.removeItem(at: folder)
        #expect(self.notesFolder.resolve() == .missing)
    }

    @Test func invalidBookmarkIsMissing() {
        self.preferences.notesFolderBookmark = Data("junk".utf8)
        #expect(self.notesFolder.resolve() == .missing)
    }

    @Test func choosingAFolderThatDoesNotExistThrows() {
        let folder = self.folders.url.appending(path: "Nowhere", directoryHint: .isDirectory)
        #expect(throws: (any Error).self) {
            try self.notesFolder.choose(folder)
        }
        #expect(self.preferences.notesFolderBookmark == nil)
    }
}
