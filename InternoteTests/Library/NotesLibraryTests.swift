import Foundation
import IntertextEditor
import IntertextHost
import Testing

@testable import Internote

@MainActor
struct NotesLibraryTests {
    static let withID = ":PROPERTIES:\n:ID:       3b6f0c2e-9a41-4d7b-8c15-2e7f4a9b6d10\n:END:\n#+TITLE: Einkauf\n\n- [ ] Milch\n"
    static let withoutID = "#+TITLE: Notiz\n\nText\n"

    let notes: NoteFolder
    let recovery: TemporaryFolder
    let recorder = EventRecorder()

    init() throws {
        self.notes = try NoteFolder()
        self.recovery = try TemporaryFolder()
    }

    /// A library on the folder's temporary path, which the library canonicalizes to the real path.
    func makeLibrary(saveDelay: Duration = .seconds(60)) -> NotesLibrary {
        let library = NotesLibrary(folder: self.notes.temporary.url, configuration: .testing(recovery: self.recovery.url, saveDelay: saveDelay))
        library.onEvent = self.recorder.record
        return library
    }

    func journalExists(for url: URL) -> Bool {
        return FileManager.default.fileExists(atPath: RecoveryStore(directory: self.recovery.url).fileURL(for: url).path(percentEncoded: false))
    }

    func text(of url: URL, in library: NotesLibrary) -> String? {
        return library.live.session.documents[url]?.text.string
    }

    /// Opens a view and types `text` at the end of the note.
    func edit(_ url: URL, in library: NotesLibrary, typing text: String) async throws -> ViewID {
        let view = try await library.openView(on: url)
        _ = try library.perform(.move(.documentEnd, extending: false), in: view)
        _ = try library.perform(.type(text), in: view)
        return view
    }

    // MARK: - Scanning

    @Test func scanIndexesEveryNoteAndSkipsTheRest() async throws {
        let first = try self.notes.write("a.org", Self.withID)
        let second = try self.notes.write("sub/b.org", Self.withoutID)
        for path in [".hidden.org", ".#a.org", "a.org~", "c.md", ".git/d.org"] {
            try self.notes.write(path, Self.withID)
        }
        try Data([0xFF, 0xFE, 0x00]).write(to: self.notes.url("binary.org"))
        let library = self.makeLibrary()
        #expect(library.folder == self.notes.url)
        await library.scan()
        #expect(library.noteCount == 2)
        #expect(self.recorder.events.count == 2)
        #expect(self.recorder.events.contains(.indexed(first)) == true)
        #expect(self.recorder.events.contains(.indexed(second)) == true)
    }

    @Test func rescanSkipsUnchangedNotesAndRemovesMissingOnes() async throws {
        let first = try self.notes.write("a.org", Self.withID)
        try self.notes.write("b.org", Self.withoutID)
        let library = self.makeLibrary()
        await library.scan()
        try self.notes.remove("a.org")
        await library.scan()
        #expect(library.noteCount == 1)
        #expect(self.recorder.events.count == 3)
        #expect(self.recorder.events.last == .removed(first))
    }

    @Test func thousandNotesIndexWithinTwoSeconds() async throws {
        for number in 0 ..< 1_000 {
            try self.notes.write("note-\(number).org", "#+TITLE: Notiz \(number)\n#+FILETAGS: :tag:\n\n- [ ] Punkt \(number)\n")
        }
        let library = self.makeLibrary()
        let duration = await ContinuousClock().measure {
            await library.scan()
        }
        #expect(library.noteCount == 1_000)
        #expect(duration < .seconds(2))
    }

    // MARK: - Watching

    @Test func watcherFollowsNewChangedAndRemovedNotes() async throws {
        let existing = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        await library.start()
        let added = try self.notes.write("new.org", Self.withoutID)
        #expect(await waitUntil { self.recorder.events.contains(.indexed(added)) })
        try self.notes.write("a.org", Self.withID + "- [ ] Brot\n")
        #expect(await waitUntil { library.live.diskVersion(of: existing) == NoteFiles.version(of: existing) && self.recorder.events.count >= 3 })
        try self.notes.remove("new.org")
        #expect(await waitUntil { self.recorder.events.contains(.removed(added)) })
        #expect(library.noteCount == 1)
        await library.shutDown()
    }

    @Test func movedFolderIsRescanned() async throws {
        let before = try self.notes.write("sub/b.org", Self.withID)
        let library = self.makeLibrary()
        await library.start()
        try FileManager.default.moveItem(at: self.notes.url.appending(path: "sub"), to: self.notes.url.appending(path: "moved"))
        let after = self.notes.url("moved/b.org")
        #expect(await waitUntil { self.recorder.events.contains(.removed(before)) && self.recorder.events.contains(.indexed(after)) })
        #expect(library.noteCount == 1)
        await library.shutDown()
    }

    @Test func eventsForOtherFilesAreIgnored() async throws {
        let library = self.makeLibrary()
        try self.notes.write("c.md", "# Markdown\n")
        await library.handle([FileWatcher.Event(url: self.notes.url("c.md"), needsRescan: false)])
        #expect(self.recorder.events.isEmpty == true)
        #expect(library.noteCount == 0)
    }

    // MARK: - Editing and saving

    @Test func autosaveWritesTheEditsAndDropsTheJournal() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary(saveDelay: .milliseconds(100))
        await library.scan()
        _ = try await self.edit(url, in: library, typing: "- [ ] Brot\n")
        #expect(library.live.isDirty(url) == true)
        #expect(await waitUntil { (try? self.notes.read("a.org")) == Self.withID + "- [ ] Brot\n" })
        #expect(await waitUntil { library.live.isDirty(url) == false && self.journalExists(for: url) == false })
    }

    @Test func firstEditInsertsTheIDOnce() async throws {
        let url = try self.notes.write("a.org", Self.withoutID)
        let library = self.makeLibrary()
        await library.scan()
        let view = try await self.edit(url, in: library, typing: "!")
        _ = try library.perform(.type("?"), in: view)
        let text = try #require(self.text(of: url, in: library))
        #expect(text.hasPrefix(":PROPERTIES:\n:ID:") == true)
        #expect(text.hasSuffix(Self.withoutID + "!?") == true)
        #expect(text.components(separatedBy: ":ID:").count == 2)
        await library.closeView(view)
        #expect(try self.notes.read("a.org") == text)
    }

    @Test func openingAndClosingWithoutEditsLeavesTheFileUntouched() async throws {
        let url = try self.notes.write("a.org", Self.withoutID)
        let version = NoteFiles.version(of: url)
        let library = self.makeLibrary()
        await library.scan()
        let view = try await library.openView(on: url)
        #expect(library.openNotes == [url])
        await library.closeView(view)
        #expect(library.openNotes.isEmpty == true)
        #expect(try self.notes.read("a.org") == Self.withoutID)
        #expect(NoteFiles.version(of: url) == version)
    }

    @Test func closingOneOfTwoViewsSavesButKeepsTheNoteOpen() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        let first = try await self.edit(url, in: library, typing: "x")
        let second = try await library.openView(on: url)
        await library.closeView(first)
        #expect(library.openNotes == [url])
        #expect(try self.notes.read("a.org") == Self.withID + "x")
        await library.closeView(second)
        await library.closeView(second)
        #expect(library.openNotes.isEmpty == true)
        #expect(throws: EditError.unknownView(second)) {
            try library.perform(.type("y"), in: second)
        }
    }

    @Test func openingAMissingNoteThrows() async {
        let library = self.makeLibrary()
        await #expect(throws: CocoaError.self) {
            _ = try await library.openView(on: self.notes.url("missing.org"))
        }
    }

    @Test func saveAllAndShutDownSaveEveryEditedNote() async throws {
        let first = try self.notes.write("a.org", Self.withID)
        let second = try self.notes.write("b.org", Self.withID)
        let library = self.makeLibrary()
        await library.start()
        _ = try await self.edit(first, in: library, typing: "1")
        await library.saveAll()
        #expect(try self.notes.read("a.org") == Self.withID + "1")
        _ = try await self.edit(second, in: library, typing: "2")
        await library.shutDown()
        #expect(try self.notes.read("b.org") == Self.withID + "2")
    }

    // MARK: - Creating

    @Test func createdNotesAreWrittenAndIndexed() async throws {
        let library = self.makeLibrary()
        let name = NoteFileName(date: NoteFileNameTests.date, title: "Einkauf", calendar: NoteFileNameTests.calendar)
        let url = try #require(await library.createNote(text: Self.withID, fileName: name))
        #expect(url == self.notes.url("20261220T152704-einkauf.org"))
        #expect(try self.notes.read("20261220T152704-einkauf.org") == Self.withID)
        #expect(self.recorder.events == [.indexed(url)])
        #expect(library.noteCount == 1)
        let second = try #require(await library.createNote(text: "Zweite\n", fileName: name))
        #expect(second == self.notes.url("20261220T152704-einkauf-2.org"))
        #expect(try self.notes.read("20261220T152704-einkauf.org") == Self.withID)
    }

    @Test func creatingFailsWhenTheFolderIsReadOnly() async throws {
        let library = self.makeLibrary()
        let folder = self.notes.url.path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder) }
        #expect(await library.createNote(text: "x", fileName: NoteFileName(date: Date(), title: "x")) == nil)
        #expect(self.recorder.events.isEmpty == true)
    }

    @Test func creatingGivesUpAfterTooManyClashes() async throws {
        let name = NoteFileName(date: NoteFileNameTests.date, title: "busy", calendar: NoteFileNameTests.calendar)
        for attempt in 1 ... NotesLibrary.maximumNameAttempts {
            try self.notes.write(name.name(attempt: attempt), "taken")
        }
        #expect(await self.makeLibrary().createNote(text: "x", fileName: name) == nil)
    }

    // MARK: - Disk changes and conflicts

    @Test func diskChangeReloadsANoteWithoutEdits() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        _ = try await library.openView(on: url)
        try self.notes.write("a.org", Self.withID + "- [ ] Brot\n")
        await library.handle([FileWatcher.Event(url: url, needsRescan: false)])
        guard case .reloaded(let reloaded, let changes)? = self.recorder.events.last else {
            Issue.record("expected a reload, got \(self.recorder.events)")
            return
        }
        #expect(reloaded == url)
        #expect(changes.isEmpty == false)
        #expect(self.text(of: url, in: library) == Self.withID + "- [ ] Brot\n")
    }

    @Test func keepingEditsOverADiskChangeSavesThem() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        _ = try await self.edit(url, in: library, typing: "mine")
        try self.notes.write("a.org", Self.withID + "theirs")
        await library.handle([FileWatcher.Event(url: url, needsRescan: false)])
        #expect(self.recorder.events.last == .conflict(url))
        #expect(library.live.conflict(in: url) != nil)
        #expect(await library.resolveConflict(in: url, keepingEdits: true).isEmpty == true)
        #expect(try self.notes.read("a.org") == Self.withID + "mine")
        #expect(library.live.isDirty(url) == false)
    }

    @Test func usingTheFileTakesItsText() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        _ = try await self.edit(url, in: library, typing: "mine")
        try self.notes.write("a.org", Self.withID + "theirs")
        await library.handle([FileWatcher.Event(url: url, needsRescan: false)])
        #expect(await library.resolveConflict(in: url, keepingEdits: false).isEmpty == false)
        #expect(self.text(of: url, in: library) == Self.withID + "theirs")
        #expect(library.live.isDirty(url) == false)
    }

    @Test func savingOverAChangedFileRaisesAConflict() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        _ = try await self.edit(url, in: library, typing: "mine")
        try self.notes.write("a.org", Self.withID + "theirs")
        await library.save(url)
        #expect(self.recorder.events.last == .conflict(url))
        #expect(try self.notes.read("a.org") == Self.withID + "theirs")
        #expect(await waitUntil { self.journalExists(for: url) })
    }

    @Test func savingARemovedFileKeepsTheEditsThenWritesItAgain() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        _ = try await self.edit(url, in: library, typing: "mine")
        try self.notes.remove("a.org")
        await library.save(url)
        #expect(library.live.isDirty(url) == true)
        #expect(self.recorder.events.isEmpty == true)
        await library.save(url)
        #expect(try self.notes.read("a.org") == Self.withID + "mine")
    }

    @Test func failedWriteKeepsTheEditsAndTheJournal() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        _ = try await self.edit(url, in: library, typing: "mine")
        let folder = self.notes.url.path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder) }
        await library.save(url)
        #expect(library.live.isDirty(url) == true)
        #expect(try self.notes.read("a.org") == Self.withID)
        #expect(await waitUntil { self.journalExists(for: url) })
    }

    @Test func diskTextEqualToTheEditsMarksTheNoteSaved() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        _ = try await self.edit(url, in: library, typing: "same")
        try self.notes.write("a.org", Self.withID + "same")
        await library.handle([FileWatcher.Event(url: url, needsRescan: false)])
        #expect(self.recorder.events.isEmpty == true)
        #expect(library.live.isDirty(url) == false)
    }

    @Test func concurrentSavesWriteOnce() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        _ = try await self.edit(url, in: library, typing: "x")
        async let first: Void = library.save(url)
        async let second: Void = library.save(url)
        _ = await (first, second)
        #expect(try self.notes.read("a.org") == Self.withID + "x")
        #expect(self.recorder.events == [.indexed(url)])
        #expect(library.live.isDirty(url) == false)
    }

    @Test func savingANoteThatIsNotOpenDoesNothing() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        await library.save(url)
        #expect(try self.notes.read("a.org") == Self.withID)
        #expect(library.openNotes.isEmpty == true)
    }

    // MARK: - Recovery

    @Test func noteWithoutACopyOnDiskRecoversFromItsJournal() async throws {
        let url = self.notes.url("new.org")
        RecoveryStore(directory: self.recovery.url).write(RecoveryJournal(document: url, base: Self.withID, embeddingBase: true))
        let library = self.makeLibrary()
        await library.start()
        #expect(try self.notes.read("new.org") == Self.withID)
        #expect(library.openNotes.isEmpty == true)
        await library.shutDown()
    }

    @Test func unsavedEditsSurviveACrash() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let crashed = self.makeLibrary()
        _ = try await self.edit(url, in: crashed, typing: "- [ ] Brot\n")
        #expect(await waitUntil { self.journalExists(for: url) })

        let library = self.makeLibrary()
        await library.start()
        #expect(try self.notes.read("a.org") == Self.withID + "- [ ] Brot\n")
        #expect(library.openNotes.isEmpty == true)
        #expect(await waitUntil { self.journalExists(for: url) == false })
        await library.shutDown()
    }

    @Test func journalThatNoLongerFitsTheFileIsKept() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let crashed = self.makeLibrary()
        _ = try await self.edit(url, in: crashed, typing: "mine")
        #expect(await waitUntil { self.journalExists(for: url) })
        try self.notes.write("a.org", Self.withID + "changed in Emacs")

        let library = self.makeLibrary()
        await library.start()
        #expect(try self.notes.read("a.org") == Self.withID + "changed in Emacs")
        #expect(library.openNotes.isEmpty == true)
        #expect(self.journalExists(for: url) == true)
        await library.shutDown()
    }

    @Test func journalOfAnotherFolderIsLeftAlone() async throws {
        let elsewhere = URL(filePath: "/tmp/elsewhere/a.org")
        RecoveryStore(directory: self.recovery.url).write(RecoveryJournal(document: elsewhere, base: "x"))
        let library = self.makeLibrary()
        await library.start()
        #expect(library.openNotes.isEmpty == true)
        #expect(self.journalExists(for: elsewhere) == true)
        await library.shutDown()
    }
}
