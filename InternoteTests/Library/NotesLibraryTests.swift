import CoreServices
import Foundation
import IntertextEditor
import IntertextHost
import IntertextText
import IntertextWorkspace
import Synchronization
import Testing

@testable import Internote

@MainActor
struct NotesLibraryTests {
    nonisolated static let withID = ":PROPERTIES:\n:ID:       3b6f0c2e-9a41-4d7b-8c15-2e7f4a9b6d10\n:END:\n#+TITLE: Einkauf\n\n- [ ] Milch\n"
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

    func recordExists(for url: URL) -> Bool {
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
        #expect(await waitUntil { library.live.diskVersion(of: existing) == self.notes.version("a.org") && self.recorder.events.count >= 3 })
        try self.notes.remove("new.org")
        #expect(await waitUntil { self.recorder.events.contains(.removed(added)) })
        #expect(library.noteCount == 1)
        await library.shutDown()
    }

    @Test func aFolderThatCouldNotBeWatchedIsReadAgainAndWatchedLater() async throws {
        try self.notes.write("a.org", Self.withID)
        // The first two watchers don't start.
        let attempts = Mutex(0)
        var configuration = LibraryConfiguration.testing(recovery: self.recovery.url)
        configuration.makeWatcher = { folder, latency in
            let attempt = attempts.withLock { count in
                count += 1
                return count
            }
            return FileWatcher(folder: folder, latency: latency, start: { attempt > 2 && FSEventStreamStart($0) })
        }
        let library = NotesLibrary(folder: self.notes.url, configuration: configuration)
        // Before the start there is nothing to catch up on.
        await library.catchUp()
        await library.start()
        #expect(library.isWatching == false)
        #expect(library.noteCount == 1)
        try self.notes.write("b.org", Self.withoutID)
        await library.catchUp()
        #expect(library.isWatching == false)
        #expect(library.noteCount == 2)
        await library.catchUp()
        #expect(library.isWatching == true)
        try self.notes.write("c.org", Self.withoutID)
        #expect(await waitUntil { library.noteCount == 3 })
        await library.catchUp()
        #expect(attempts.withLock { $0 } == 3)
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

    @Test func autosaveWritesTheEditsAndDropsTheRecord() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary(saveDelay: .milliseconds(100))
        await library.scan()
        _ = try await self.edit(url, in: library, typing: "- [ ] Brot\n")
        #expect(library.live.isDirty(url) == true)
        #expect(await waitUntil { (try? self.notes.read("a.org")) == Self.withID + "- [ ] Brot\n" })
        #expect(await waitUntil { library.live.isDirty(url) == false && self.recordExists(for: url) == false })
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

    @Test func replacingTextInsertsTheIDBeforeIt() async throws {
        let url = try self.notes.write("a.org", Self.withoutID)
        let library = self.makeLibrary()
        await library.scan()
        let view = try await library.openView(on: url)
        let start = Self.withoutID.utf8.count - 5
        let changes = library.replace(start ..< start + 4, with: "Neu", in: url)
        #expect(changes.count == 2)
        let text = try #require(self.text(of: url, in: library))
        #expect(text.hasPrefix(":PROPERTIES:\n:ID:") == true)
        #expect(text.hasSuffix("#+TITLE: Notiz\n\nNeu\n") == true)
        #expect(library.replace(0 ..< 0, with: "x", in: self.notes.url("missing.org")).isEmpty == true)
        #expect(library.replace(10_000 ..< 10_001, with: "x", in: url).isEmpty == true)
        #expect(self.text(of: url, in: library) == text)
        await library.closeView(view)
    }

    @Test func aKeywordOfInternoteGoesIntoTheHeader() async throws {
        let url = try self.notes.write("a.org", Self.withoutID)
        let library = self.makeLibrary()
        await library.scan()
        let view = try await library.openView(on: url)
        #expect(library.editHeader(of: url) { NoteSharing.setting(nil, in: $0) }.isEmpty == true)
        #expect(self.text(of: url, in: library) == Self.withoutID)
        #expect(library.editHeader(of: url) { NoteSharing.setting(.private, in: $0) }.count == 2)
        let text = try #require(self.text(of: url, in: library))
        #expect(text.wholeMatch(of: /:PROPERTIES:\n:ID: \S+\n:END:\n#\+TITLE: Notiz\n#\+INTERNOTE_SHARING: private\n\nText\n/) != nil)
        await library.closeView(view)
        #expect(try self.notes.read("a.org") == text)
    }

    /// The first edit in the source view of a note whose drawer has no ID yet: before the place of the ID, right at it, after it, and
    /// across it.
    @Test(arguments: [(0 ..< 1, "%"), (0 ..< 13, "x\n"), (13 ..< 14, "%"), (13 ..< 13, "# x\n"), (36 ..< 40, "Neu"), (5 ..< 20, "ä")])
    func theFirstEditChangesTheTextItSelected(range: Range<Int>, replacement: String) async throws {
        let source = ":PROPERTIES:\n:CREATED: gestern\n:END:\nText\n"
        let url = try self.notes.write("a.org", source)
        let library = self.makeLibrary()
        await library.scan()
        _ = try await library.openView(on: url)
        let changes = library.replace(range, with: replacement, in: url)
        let expected = try TextSnapshot(source).replacing([TextReplacement(range: range, text: replacement)]).string
        // The changes lead to the text step by step, as the editor follows them, and the ID is a line or a drawer of its own.
        let edited = try changes.reduce(TextSnapshot(source)) { try $0.replacing($1.replacements) }.string
        let text = try #require(self.text(of: url, in: library))
        #expect(edited == text)
        #expect(changes.count == 2)
        let id = try #require(changes.last?.replacements.first)
        #expect(id.range.isEmpty == true)
        #expect(id.text.contains(":ID: ") == true)
        #expect(text.replacing(id.text, with: "", maxReplacements: 1) == expected)
    }

    @Test func pastingAnIDAddsNoOther() async throws {
        let url = try self.notes.write("a.org", "Text\n")
        let library = self.makeLibrary()
        await library.scan()
        _ = try await library.openView(on: url)
        #expect(library.replace(0 ..< 0, with: ":PROPERTIES:\n:ID: mine\n:END:\n", in: url).count == 1)
        #expect(self.text(of: url, in: library) == ":PROPERTIES:\n:ID: mine\n:END:\nText\n")
    }

    @Test func openingAndClosingWithoutEditsLeavesTheFileUntouched() async throws {
        let url = try self.notes.write("a.org", Self.withoutID)
        let path = url.path(percentEncoded: false)
        let modified = try FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date
        let library = self.makeLibrary()
        await library.scan()
        let view = try await library.openView(on: url)
        #expect(library.openNotes == [url])
        await library.closeView(view)
        #expect(library.openNotes.isEmpty == true)
        #expect(try self.notes.read("a.org") == Self.withoutID)
        #expect(try FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date == modified)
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
        await #expect(throws: LibraryError.unknownNote(self.notes.url("missing.org"))) {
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
        let name = NoteFileName(date: NoteFileNameTests.date, title: "Einkauf", timeZone: NoteFileNameTests.calendar.timeZone)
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
        let name = NoteFileName(date: NoteFileNameTests.date, title: "busy", timeZone: NoteFileNameTests.calendar.timeZone)
        for attempt in 1 ... NotesLibrary.maximumNameAttempts {
            try self.notes.write(name.name(attempt: attempt), "taken")
        }
        #expect(await self.makeLibrary().createNote(text: "x", fileName: name) == nil)
    }

    // MARK: - Ticking

    static let drawer = ":PROPERTIES:\n:ID: x\n:END:\n"
    static let groceries = Self.drawer + "* Groceries [1/3]\n- [X] Bread\n- [ ] Milk\n- [-] Fruit [0/1]\n  - [ ] Apples\n* TODO Call back\n"

    func offset(of marker: String, in text: String) throws -> Int {
        let range = try #require(text.range(of: marker))
        return text.utf8.distance(from: text.startIndex, to: range.lowerBound)
    }

    @Test func tickingChangesOnlyTheCheckboxAndItsCounters() async throws {
        let url = try self.notes.write("list.org", Self.groceries)
        let library = self.makeLibrary()
        await library.scan()
        let view = try await library.openView(on: url)
        try await library.toggleCheckbox(in: url, at: try self.offset(of: "[ ] Milk", in: Self.groceries))
        #expect(try self.notes.read("list.org") == Self.groceries.replacingOccurrences(of: "[1/3]", with: "[2/3]").replacingOccurrences(of: "[ ] Milk", with: "[X] Milk"))
        try await library.toggleCheckbox(in: url, at: try self.offset(of: "[ ] Apples", in: Self.groceries))
        #expect(try self.notes.read("list.org").contains("- [X] Fruit [1/1]\n  - [X] Apples") == true)
        #expect(self.recorder.events.last == .indexed(url))
        await library.closeView(view)
        #expect(library.openNotes.isEmpty == true)
    }

    @Test(arguments: ["* NEXT Plan\n", "* TODO Call\n", "Plain text\n"])
    func placesWithoutAnythingToTickThrow(source: String) async throws {
        let url = try self.notes.write("a.org", source)
        let library = self.makeLibrary()
        await library.scan()
        _ = try await library.openView(on: url)
        await #expect(throws: WorkspaceError.self) {
            try await library.toggleCheckbox(in: url, at: 2)
        }
        #expect(try self.notes.read("a.org") == source)
    }

    @Test func unknownNotesThrow() async throws {
        let library = self.makeLibrary()
        let outside = URL(filePath: "/elsewhere/a.org")
        await #expect(throws: LibraryError.unknownNote(outside)) {
            try await library.toggleCheckbox(in: outside, at: 0)
        }
        let missing = self.notes.url("missing.org")
        await #expect(throws: LibraryError.unknownNote(missing)) {
            try await library.toggleCheckbox(in: missing, at: 0)
        }
        // Only an open note can be ticked.
        let closed = try self.notes.write("a.org", "- [ ] Milch\n")
        await library.scan()
        await #expect(throws: LibraryError.unknownNote(closed)) {
            try await library.toggleCheckbox(in: closed, at: 2)
        }
    }

    @Test func trashingAddsAFileTagAndPuttingBackRemovesIt() async throws {
        let url = try self.notes.write("a.org", Self.drawer + "* Kopf\n")
        let titled = try self.notes.write("b.org", Self.drawer + "#+TITLE: Einkauf\n\nMilch\n")
        let library = self.makeLibrary()
        await library.scan()
        try await library.setTrashed(true, in: url)
        #expect(try self.notes.read("a.org") == Self.drawer + "#+FILETAGS: :@Trash:\n* Kopf\n")
        #expect(self.recorder.events.last == .indexed(url))
        try await library.setTrashed(true, in: titled)
        #expect(try self.notes.read("b.org") == Self.drawer + "#+TITLE: Einkauf\n#+FILETAGS: :@Trash:\n\nMilch\n")
        // An open note is edited in its session and saved, with its unsaved edits.
        let view = try await library.openView(on: titled)
        _ = library.replace(Self.drawer.utf8.count ..< Self.drawer.utf8.count, with: "# x\n", in: titled)
        try await library.setTrashed(false, in: titled)
        #expect(try self.notes.read("b.org").contains("#+TITLE: Einkauf\n\nMilch\n") == true)
        #expect(try self.notes.read("b.org").contains("# x\n") == true)
        await library.closeView(view)
    }

    @Test func aClosedNoteGetsASharingAndLosesIt() async throws {
        let url = try self.notes.write("a.org", Self.drawer + "#+TITLE: Einkauf\n\nMilch\n")
        let library = self.makeLibrary()
        await library.scan()
        try await library.setSharing(.private, in: url)
        #expect(try self.notes.read("a.org") == Self.drawer + "#+TITLE: Einkauf\n#+INTERNOTE_SHARING: private\n\nMilch\n")
        #expect(self.recorder.events.last == .indexed(url))
        try await library.setSharing(.public, in: url)
        #expect(try self.notes.read("a.org").contains("#+INTERNOTE_SHARING: public\n") == true)
        try await library.setSharing(nil, in: url)
        #expect(try self.notes.read("a.org") == Self.drawer + "#+TITLE: Einkauf\n\nMilch\n")
        // Without anything to change, a note doesn't even get its ID.
        let plain = try self.notes.write("b.org", "Text\n")
        await library.scan()
        try await library.setSharing(nil, in: plain)
        #expect(try self.notes.read("b.org") == "Text\n")
    }

    @Test func theFirstTickOrDeletionBringsAnID() async throws {
        let library = self.makeLibrary()
        let list = try self.notes.write("list.org", "- [ ] eins\n- [ ] zwei\n")
        let note = try self.notes.write("note.org", "Text\n")
        let open = try self.notes.write("open.org", ":PROPERTIES:\n:CREATED: x\n:END:\n- [ ] eins\n")
        await library.scan()
        // Putting back a note that isn't deleted changes nothing, so it brings no ID either.
        try await library.setTrashed(false, in: note)
        #expect(try self.notes.read("note.org") == "Text\n")
        _ = try await library.openView(on: list)
        try await library.toggleCheckbox(in: list, at: 2)
        // The drawer above moved the second item.
        let text = try #require(self.text(of: list, in: library))
        try await library.toggleCheckbox(in: list, at: try self.offset(of: "[ ] zwei", in: text))
        try await library.setTrashed(true, in: note)
        _ = try await library.openView(on: open)
        try await library.toggleCheckbox(in: open, at: 37)
        let isExpected = { (path: String, pattern: Regex<Substring>) in try self.notes.read(path).wholeMatch(of: pattern) != nil }
        #expect(try isExpected("list.org", /:PROPERTIES:\n:ID: \S+\n:END:\n- \[X\] eins\n- \[X\] zwei\n/) == true)
        #expect(try isExpected("note.org", /:PROPERTIES:\n:ID: \S+\n:END:\n#\+FILETAGS: :@Trash:\nText\n/) == true)
        #expect(try isExpected("open.org", /:PROPERTIES:\n:ID: \S+\n:CREATED: x\n:END:\n- \[X\] eins\n/) == true)
        try await library.setTrashed(false, in: open)
    }

    @Test func onlyANoteThatIsDeletedOnDiskGoesToTheSystemsTrash() async throws {
        let deleted = "#+FILETAGS: :@Trash:\n\nText\n"
        let url = try self.notes.write("a.org", deleted)
        let library = self.makeLibrary()
        await library.scan()
        let recycler = RecyclerSpy()
        let refuses = { (expected: LibraryError) async in
            await #expect(throws: expected) {
                try await library.recycle(url, at: self.notes.version("a.org") ?? DiskVersion("none"), with: recycler)
            }
            #expect(recycler.recycled.isEmpty == true)
        }
        // Another app put it back, or put another note at its place, before the library heard of it.
        try self.notes.write("a.org", "Text\n")
        await refuses(.noteChanged(url))
        #expect(self.recorder.events.last == .indexed(url))
        try self.notes.write("a.org", "#+CATEGORY: Trash\n")
        await refuses(.noteChanged(url))
        try self.notes.remove("a.org")
        await refuses(.unknownNote(url))
        // A note with unsaved edits stays.
        try self.notes.write("a.org", deleted)
        let view = try await self.edit(url, in: library, typing: "x")
        await refuses(.noteChanged(url))
        await library.closeView(view)
        recycler.error = CocoaError(.featureUnsupported)
        await refuses(.writeFailed(CocoaError(.featureUnsupported).localizedDescription))
        #expect(library.noteCount == 1)
        recycler.error = nil
        try await library.recycle(url, at: self.notes.version("a.org") ?? DiskVersion("none"), with: recycler)
        #expect(recycler.recycled == [url])
        #expect(library.noteCount == 0)
        #expect(self.recorder.events.last == .removed(url))
    }

    /// The user saw another note than the one that is there now, though both are deleted. Nothing may go away that nobody looked at.
    @Test func anotherDeletedNoteAtTheSamePlaceStays() async throws {
        let url = try self.notes.write("a.org", "#+FILETAGS: :@Trash:\nAlt\n")
        let library = self.makeLibrary()
        await library.scan()
        let seen = try #require(self.notes.version("a.org"))
        let other = "#+FILETAGS: :@Trash:\nWichtig\n"
        try self.notes.write("a.org", other)
        let recycler = RecyclerSpy()
        await #expect(throws: LibraryError.noteChanged(url)) {
            try await library.recycle(url, at: seen, with: recycler)
        }
        #expect(recycler.recycled.isEmpty == true)
        #expect(try self.notes.read("a.org") == other)
        // The row follows, and then the user can decide about this one.
        #expect(self.recorder.events.last == .indexed(url))
        #expect(library.live.diskVersion(of: url) == self.notes.version("a.org"))
        try await library.recycle(url, at: try #require(self.notes.version("a.org")), with: recycler)
        #expect(recycler.recycled == [url])
    }

    @Test func trashingUnknownOrMissingNotesThrows() async throws {
        let url = try self.notes.write("a.org", "Text\n")
        let library = self.makeLibrary()
        let missing = self.notes.url("missing.org")
        await #expect(throws: LibraryError.unknownNote(missing)) {
            try await library.setTrashed(true, in: missing)
        }
        let outside = URL(filePath: "/outside/a.org")
        await #expect(throws: LibraryError.unknownNote(outside)) {
            try await library.setTrashed(true, in: outside)
        }
        await library.scan()
        try self.notes.remove("a.org")
        await #expect(throws: LibraryError.unknownNote(url)) {
            try await library.setTrashed(true, in: url)
        }
    }

    @Test func aFileThatChangedIsReadBeforeItIsDeleted() async throws {
        let url = try self.notes.write("list.org", Self.groceries)
        let library = self.makeLibrary()
        await library.scan()
        try self.notes.write("list.org", "- [ ] Changed in Emacs\n" + Self.groceries)
        try await library.setTrashed(true, in: url)
        let text = try self.notes.read("list.org")
        #expect(text.contains("- [ ] Changed in Emacs\n") == true)
        #expect(text.contains("#+FILETAGS: :@Trash:\n") == true)
        #expect(library.live.diskVersion(of: url) == self.notes.version("list.org"))
    }

    @Test func overlappingTicksAllCount() async throws {
        let url = try self.notes.write("list.org", Self.drawer + "- [ ] eins\n- [ ] zwei\n- [ ] drei\n")
        let start = Self.drawer.utf8.count
        let library = self.makeLibrary()
        await library.scan()
        _ = try await library.openView(on: url)
        async let first: Void = library.toggleCheckbox(in: url, at: start + 2)
        async let second: Void = library.toggleCheckbox(in: url, at: start + 13)
        async let third: Void = library.toggleCheckbox(in: url, at: start + 24)
        _ = try await (first, second, third)
        #expect(try self.notes.read("list.org") == Self.drawer + "- [X] eins\n- [X] zwei\n- [X] drei\n")
    }

    @Test func aDeletionAndOpeningTheNoteDoNotOverlap() async throws {
        let url = try self.notes.write("list.org", Self.drawer + "- [ ] eins\n")
        let library = self.makeLibrary()
        await library.scan()
        async let deletion: Void = library.setTrashed(true, in: url)
        async let view = library.openView(on: url)
        _ = try await (deletion, view)
        #expect(self.text(of: url, in: library) == Self.drawer + "#+FILETAGS: :@Trash:\n- [ ] eins\n")
        #expect(library.live.isDirty(url) == false)
    }

    @Test func aScanDoesNotUndoWhatTheAppWroteMeanwhile() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        await library.scan()
        _ = try await self.edit(url, in: library, typing: "mine")
        // The scan may read the file before or after the save writes it and the new note is created.
        async let scan: Void = library.scan()
        async let save = library.save(url)
        async let created = library.createNote(text: "Neu\n", fileName: NoteFileName(date: Date(), title: "Neu"))
        _ = await (scan, save, created)
        #expect(self.text(of: url, in: library) == Self.withID + "mine")
        #expect(library.live.isDirty(url) == false)
        #expect(library.live.conflict(in: url) == nil)
        #expect(library.noteCount == 2)
        #expect(
            self.recorder.events.contains { event in
                if case .reloaded = event {
                    return true
                }
                return false
            } == false)
    }

    @Test func failedWritesThrow() async throws {
        let url = try self.notes.write("list.org", Self.groceries)
        let library = self.makeLibrary()
        await library.scan()
        let folder = self.notes.url.path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder) }
        await #expect(throws: LibraryError.self) {
            try await library.setTrashed(true, in: url)
        }
        #expect(try self.notes.read("list.org") == Self.groceries)
        try self.notes.setPermissions(0, of: "list.org")
        await #expect(throws: LibraryError.self) {
            try await library.setTrashed(true, in: url)
        }
    }

    @Test func openNotesGetAnUndoableEditAndAreSaved() async throws {
        let url = try self.notes.write("list.org", Self.groceries)
        let library = self.makeLibrary()
        await library.scan()
        let view = try await self.edit(url, in: library, typing: "- [ ] Eggs\n")
        // The first edit inserted the note's ID at the top, so offsets count in the current text.
        let current = try #require(self.text(of: url, in: library))
        let expected = current.replacingOccurrences(of: "[1/3]", with: "[2/3]").replacingOccurrences(of: "[ ] Milk", with: "[X] Milk")
        try await library.toggleCheckbox(in: url, at: try self.offset(of: "[ ] Milk", in: current))
        #expect(self.text(of: url, in: library) == expected)
        #expect(try self.notes.read("list.org") == expected)
        _ = try library.perform(.undo, in: view)
        #expect(self.text(of: url, in: library) == current)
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

    @Test func anUnreadableFileChangesNothing() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = await self.relaunch()
        let view = try await library.openView(on: url)
        try Data([0x41, 0xFF, 0x0A]).write(to: url)
        await self.report(url, to: library)
        await library.scan()
        #expect(library.live.isDirty(url) == false)
        await library.closeView(view)
        #expect(library.noteCount == 1)
        #expect(self.recorder.events.contains(.removed(url)) == false)
        await #expect(throws: LibraryError.self) {
            _ = try await library.openView(on: url)
        }
        await #expect(throws: LibraryError.self) {
            try await library.setTrashed(true, in: url)
        }
        await library.shutDown()
        #expect(self.recordExists(for: url) == false)
        // The repaired file is taken as it is, also by the next launch.
        try self.notes.write("a.org", "#+TITLE: Repariert\n")
        await (await self.relaunch()).shutDown()
        #expect(try self.notes.read("a.org") == "#+TITLE: Repariert\n")
    }

    @Test func notesInAnUnreadableFolderStay() async throws {
        let url = try self.notes.write("sub/a.org", Self.withID)
        let gone = try self.notes.write("b.org", Self.withoutID)
        let library = self.makeLibrary()
        await library.scan()
        try self.notes.setPermissions(0, of: "sub")
        try self.notes.remove("b.org")
        await library.scan()
        try self.notes.setPermissions(0o755, of: "sub")
        #expect(library.isUnread(url) == true)
        #expect(library.noteCount == 1)
        #expect(self.recorder.events.contains(.removed(url)) == false)
        #expect(self.recorder.events.last == .removed(gone))
        await library.scan()
        #expect(library.isUnread(url) == false)
        try self.notes.remove("sub/a.org")
        await library.scan()
        #expect(self.recorder.events.last == .removed(url))
    }

    @Test func aRecordWaitsWhileItsFileCannotBeRead() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        try await self.crash(editing: url, typing: "mine")
        try self.notes.setPermissions(0, of: "a.org")
        let library = await self.relaunch()
        #expect(library.openNotes.isEmpty == true)
        #expect(self.recordExists(for: url) == true)
        // Opening the note later brings the unsaved text back.
        try self.notes.setPermissions(0o644, of: "a.org")
        let view = try await library.openView(on: url)
        #expect(self.text(of: url, in: library) == Self.withID + "mine")
        await library.closeView(view)
        #expect(try self.notes.read("a.org") == Self.withID + "mine")
        await library.shutDown()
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
        #expect(await waitUntil { self.recordExists(for: url) })
    }

    @Test func aForeignChangeOfTheSameLengthAndTimeIsAConflict() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        _ = try await self.edit(url, in: library, typing: "mine")
        let path = url.path(percentEncoded: false)
        let modified = try #require(try FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date)
        let theirs = Self.withID.replacing("Milch", with: "Butte")
        try self.notes.write("a.org", theirs)
        try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: path)
        await library.save(url)
        #expect(library.conflicts == [url])
        #expect(try self.notes.read("a.org") == theirs)
    }

    @Test func aForeignChangeThatIsTakenBackEndsTheConflict() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        _ = try await self.edit(url, in: library, typing: "mine")
        try self.notes.write("a.org", "theirs")
        await self.report(url, to: library)
        #expect(library.conflicts == [url])
        try self.notes.write("a.org", Self.withID)
        await self.report(url, to: library)
        #expect(library.conflicts.isEmpty == true)
        #expect(self.recorder.events.last == .conflict(url))
        await library.save(url)
        #expect(try self.notes.read("a.org") == Self.withID + "mine")
    }

    @Test func savingARemovedFileWritesItAgain() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        _ = try await self.edit(url, in: library, typing: "mine")
        try self.notes.remove("a.org")
        #expect(await library.save(url) == .saved)
        #expect(try self.notes.read("a.org") == Self.withID + "mine")
        #expect(library.live.isDirty(url) == false)
        #expect(self.recorder.events == [.indexed(url), .indexed(url)])
    }

    /// A note that is a symbolic link to a file outside the folder.
    func linkNote(_ text: String) throws -> (note: URL, target: URL) {
        let target = NoteFiles.canonical(self.recovery.url).appending(path: "target.org")
        try Data(text.utf8).write(to: target)
        try FileManager.default.createSymbolicLink(at: self.notes.url("a.org"), withDestinationURL: target)
        return (self.notes.url("a.org"), target)
    }

    @Test func aConflictOfALinkedNoteIsTheNotesOwn() async throws {
        let (url, target) = try self.linkNote(Self.withID)
        let library = self.makeLibrary()
        await library.scan()
        _ = try await self.edit(url, in: library, typing: "mine")
        // The folder watcher doesn't see a file outside the folder.
        try Data("theirs\n".utf8).write(to: target)
        #expect(await library.save(url) == .conflict(.kept))
        #expect(library.conflicts == [url])
        #expect(try String(contentsOf: target, encoding: .utf8) == "theirs\n")
        _ = await library.resolveConflict(in: url, keepingEdits: true)
        #expect(try String(contentsOf: target, encoding: .utf8) == Self.withID + "mine")
    }

    @Test func aLinkWithoutItsFileFailsTheSaveOnce() async throws {
        let (url, target) = try self.linkNote(Self.withID)
        let library = self.makeLibrary()
        await library.scan()
        _ = try await self.edit(url, in: library, typing: "mine")
        try FileManager.default.removeItem(at: target)
        var outcome: NoteSaveOutcome?
        let save = Task { outcome = await library.save(url) }
        #expect(await waitUntil { outcome != nil })
        #expect(outcome?.needsDecision == true)
        #expect(outcome?.isAtRisk == false)
        // The next launch neither hangs nor loses the text.
        var next: NotesLibrary?
        let launch = Task { next = await self.relaunch() }
        #expect(await waitUntil { next != nil })
        #expect(next?.unsavedNotes == [url])
        save.cancel()
        launch.cancel()
        await next?.shutDown()
    }

    @Test func aNoteInADeletedFolderIsWrittenAgain() async throws {
        let url = try self.notes.write("sub/a.org", Self.withID)
        let library = self.makeLibrary()
        await library.scan()
        let view = try await self.edit(url, in: library, typing: "mine")
        try self.notes.remove("sub")
        #expect(await library.closeView(view) == .saved)
        #expect(try self.notes.read("sub/a.org") == Self.withID + "mine")
        // The notes folder itself is never made anew: it may be on a volume that isn't there now.
        _ = try await self.edit(url, in: library, typing: "!")
        try FileManager.default.removeItem(at: self.notes.url)
        #expect(await library.save(url).needsDecision == true)
        #expect(FileManager.default.fileExists(atPath: self.notes.url.path(percentEncoded: false)) == false)
    }

    @Test func aScanNeverTakesASaveBackThatWasRunningWhenItStarted() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        for number in 0 ..< 60 {
            try self.notes.write("other-\(number).org", Self.withoutID)
        }
        let library = self.makeLibrary()
        await library.scan()
        let view = try await library.openView(on: url)
        for number in 0 ..< 40 {
            _ = try library.perform(.move(.documentEnd, extending: false), in: view)
            _ = try library.perform(.type("\(number)\n"), in: view)
            let expected = self.text(of: url, in: library)
            let save = Task { await library.save(url) }
            await Task.yield()
            await library.scan()
            _ = await save.value
            #expect(self.text(of: url, in: library) == expected)
        }
        #expect(library.conflicts.isEmpty == true)
        #expect(
            self.recorder.events.contains { event in
                if case .reloaded = event {
                    return true
                }
                return false
            } == false)
    }

    @Test func theEndOfAConflictIsAnnounced() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        _ = try await self.edit(url, in: library, typing: "mine")
        try self.notes.write("a.org", "theirs")
        await self.report(url, to: library)
        try self.notes.remove("a.org")
        await self.report(url, to: library)
        #expect(library.conflicts.isEmpty == true)
        #expect(self.recorder.events == [.indexed(url), .conflict(url), .conflict(url)])
    }

    @Test func eventsForFilesOutsideTheFolderChangeNothing() async throws {
        let library = self.makeLibrary()
        let depth = self.notes.url.pathComponents.count
        let outside = NoteFiles.canonical(self.recovery.url).appending(path: (0 ..< depth).map { "\($0)" }.joined(separator: "/")).appending(path: "a.org")
        try FileManager.default.createDirectory(at: outside.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(Self.withID.utf8).write(to: outside)
        await self.report(outside, to: library)
        #expect(self.recorder.events.isEmpty == true)
    }

    @Test func aFailedSaveIsReportedUntilItWorks() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        let view = try await self.edit(url, in: library, typing: "mine")
        try self.notes.setPermissions(0o555)
        guard case .failed(let reason, .kept) = await library.save(url) else {
            Issue.record("expected a failed save whose text is kept")
            return
        }
        #expect(library.saveFailures == [url: reason])
        #expect(self.recorder.events.last == .saveFailed(url))
        #expect(try self.notes.read("a.org") == Self.withID)
        #expect(self.recordExists(for: url) == true)
        // Closing the last view gives nothing up.
        #expect(await library.closeView(view).needsDecision == true)
        #expect(library.openNotes == [url])
        #expect(await library.saveAll().keys.contains(url) == true)
        try self.notes.setPermissions(0o755)
        #expect(await library.saveAll().isEmpty == true)
        #expect(library.saveFailures.isEmpty == true)
        #expect(self.recorder.events.last == .saveFailed(url))
        #expect(try self.notes.read("a.org") == Self.withID + "mine")
        #expect(library.openNotes.isEmpty == true)
    }

    /// Another app writes the file twice while the app replaces it. After a restart both of its texts and the unsaved one are there.
    @Test func aContestedSaveLosesNeitherSide() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        var configuration = LibraryConfiguration.testing(recovery: self.recovery.url)
        configuration.moves = NoteReplacementTests.contested(["first\n", "second\n"])
        let library = NotesLibrary(folder: self.notes.temporary.url, configuration: configuration)
        library.onEvent = self.recorder.record
        _ = try await self.edit(url, in: library, typing: "mine")
        #expect(await library.save(url) == .conflict(.kept))
        guard case .displaced(url, "Einkauf", let copy)? = self.recorder.events.first(where: { $0.url == url && $0 != .conflict(url) && $0 != .indexed(url) }) else {
            Issue.record("expected to be told about the copy")
            return
        }
        #expect(library.live.conflict(in: url)?.text == "first\n")
        await library.shutDown()
        let next = self.makeLibrary()
        await next.start()
        #expect(next.conflicts == [url])
        #expect(self.text(of: url, in: next) == Self.withID + "mine")
        #expect(try self.notes.read("a.org") == "first\n")
        #expect(try String(contentsOf: copy, encoding: .utf8) == "second\n")
        await next.shutDown()
    }

    @Test func aFileThatGoesBackToItsOldTextIsSavedOver() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        var configuration = LibraryConfiguration.testing(recovery: self.recovery.url)
        let counter = NoteReplacementTests.Counter()
        // Another app writes, and takes that back once the app has put its version back.
        configuration.moves.exchange = { first, second in
            let index = counter.next()
            if index == 0 {
                try? Data("theirs".utf8).write(to: second, options: .atomic)
            }
            let code = FileMoves.live.exchange(first, second)
            if index == 1 {
                try? Data(Self.withID.utf8).write(to: second, options: .atomic)
            }
            return code
        }
        let library = NotesLibrary(folder: self.notes.temporary.url, configuration: configuration)
        _ = try await self.edit(url, in: library, typing: "mine")
        #expect(await library.save(url) == .saved)
        #expect(try self.notes.read("a.org") == Self.withID + "mine")
        #expect(library.live.isDirty(url) == false)
        await library.shutDown()
    }

    @Test func textThatCannotBeKeptIsAtRisk() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        _ = try await self.edit(url, in: library, typing: "mine")
        let recovery = self.recovery.url.path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: recovery)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: recovery) }
        try self.notes.setPermissions(0o555)
        let failed = await library.save(url)
        try self.notes.setPermissions(0o755)
        #expect(failed.isAtRisk == true)
        #expect(failed.needsDecision == true)
        try self.notes.write("a.org", "theirs")
        #expect(await library.save(url) == .conflict(.atRisk))
        #expect(library.saveFailures.isEmpty == true)
    }

    @Test func outcomesSayWhatTheUserMustKnow() throws {
        #expect(NoteSaveOutcome.saved.needsDecision == false)
        #expect([NoteSaveOutcome.saved, .conflict(.atRisk), .failed("x", .kept)].map(\.reason) == [nil, nil, "x"])
        #expect(NoteSaveOutcome.saved.isAtRisk == false)
        #expect(NoteSaveOutcome.conflict(.kept).needsDecision == false)
        #expect(NoteSaveOutcome.conflict(.atRisk).needsDecision == true)
        #expect(NoteSaveOutcome.failed("x", .kept).needsDecision == true)
        #expect(NoteSaveOutcome.failed("x", .kept).isAtRisk == false)
        let url = self.notes.url("a.org")
        try NoteSaveOutcome.saved.check(url)
        #expect(throws: LibraryError.noteChanged(url)) {
            try NoteSaveOutcome.conflict(.kept).check(url)
        }
        #expect(throws: LibraryError.writeFailed("x")) {
            try NoteSaveOutcome.failed("x", .kept).check(url)
        }
    }

    @Test func tickingAndTrashingAnOpenNoteThrowWhenItCannotBeSaved() async throws {
        let url = try self.notes.write("a.org", "- [ ] eins\n")
        let library = self.makeLibrary()
        await library.scan()
        _ = try await library.openView(on: url)
        try self.notes.setPermissions(0o555)
        await #expect(throws: LibraryError.self) {
            try await library.toggleCheckbox(in: url, at: 2)
        }
        await #expect(throws: LibraryError.self) {
            try await library.setTrashed(true, in: url)
        }
        try self.notes.setPermissions(0o755)
        #expect(try self.notes.read("a.org") == "- [ ] eins\n")
    }

    @Test func theTitleIsTheListsTitle() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        await library.scan()
        #expect(library.title(of: url) == "Einkauf")
        #expect(library.title(of: self.notes.url("b.org")) == "b")
    }

    @Test func diskTextEqualToTheEditsMarksTheNoteSaved() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        _ = try await self.edit(url, in: library, typing: "same")
        try self.notes.write("a.org", Self.withID + "same")
        #expect(await waitUntil { self.recordExists(for: url) })
        await self.report(url, to: library)
        #expect(self.recorder.events == [.indexed(url), .indexed(url), .conflict(url)])
        #expect(library.live.isDirty(url) == false)
        #expect(await waitUntil { self.recordExists(for: url) == false })
    }

    @Test func concurrentSavesWriteOnce() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let library = self.makeLibrary()
        _ = try await self.edit(url, in: library, typing: "x")
        async let first = library.save(url)
        async let second = library.save(url)
        _ = await (first, second)
        #expect(try self.notes.read("a.org") == Self.withID + "x")
        // Once for opening a note nobody had seen yet, and once for the save.
        #expect(self.recorder.events == [.indexed(url), .indexed(url)])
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

    /// Another start of the app, with the notes and records the last one left.
    func relaunch() async -> NotesLibrary {
        let library = self.makeLibrary()
        await library.start()
        return library
    }

    /// Types into a note without saving and leaves only the recovery record, as a crash does.
    func crash(editing url: URL, typing text: String) async throws {
        let library = self.makeLibrary()
        _ = try await self.edit(url, in: library, typing: text)
        #expect(await waitUntil { self.recordExists(for: url) })
    }

    /// Reports the file's state on disk, as the folder watcher does.
    func report(_ url: URL, to library: NotesLibrary) async {
        await library.handle([FileWatcher.Event(url: url, needsRescan: false)])
    }

    /// The mark at the start of the file isn't part of the text, in the record neither.
    @Test func unsavedTextOfAMarkedFileComesBack() async throws {
        let url = self.notes.url("a.org")
        try (NoteFiles.byteOrderMark + Data(Self.withID.utf8)).write(to: url)
        let library = self.makeLibrary()
        _ = try await self.edit(url, in: library, typing: "mine")
        #expect(await waitUntil { self.recordExists(for: url) })
        // The app is gone without a save.
        let next = await self.relaunch()
        #expect(next.conflicts.isEmpty == true)
        #expect(try Data(contentsOf: url) == NoteFiles.byteOrderMark + Data((Self.withID + "mine").utf8))
        await next.shutDown()
    }

    @Test func aNoteWithoutAFileIsWrittenFromItsRecord() async throws {
        let url = self.notes.url("new.org")
        await RecoveryStore.leave(RecoveryRecord(document: url, baseDigest: nil, text: Self.withID), in: self.recovery.url)
        let library = await self.relaunch()
        #expect(try self.notes.read("new.org") == Self.withID)
        #expect(library.openNotes.isEmpty == true)
        await library.shutDown()
    }

    @Test func unsavedEditsSurviveACrash() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        try await self.crash(editing: url, typing: "- [ ] Brot\n")
        let library = await self.relaunch()
        #expect(try self.notes.read("a.org") == Self.withID + "- [ ] Brot\n")
        #expect(library.openNotes.isEmpty == true)
        #expect(await waitUntil { self.recordExists(for: url) == false })
        await library.shutDown()
    }

    @Test func aRecordOfTheFilesOwnTextIsDropped() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        try await self.crash(editing: url, typing: "mine")
        try self.notes.write("a.org", Self.withID + "mine")
        let library = await self.relaunch()
        #expect(library.openNotes.isEmpty == true)
        #expect(await waitUntil { self.recordExists(for: url) == false })
        await library.shutDown()
    }

    @Test func aReplacedFileSurvivesTheLaunchAndBecomesAConflict() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        // The file disappears while the note is open, so the record belongs to no file.
        let crashed = self.makeLibrary()
        _ = try await self.edit(url, in: crashed, typing: "mine")
        try self.notes.remove("a.org")
        await self.report(url, to: crashed)
        _ = crashed.replace(0 ..< 0, with: "# x\n", in: url)
        #expect(await waitUntil { (try? String(contentsOf: RecoveryStore(directory: self.recovery.url).fileURL(for: url), encoding: .utf8))?.contains("# x") == true })
        try self.notes.write("a.org", "#+TITLE: Anderes\n")

        let library = await self.relaunch()
        #expect(try self.notes.read("a.org") == "#+TITLE: Anderes\n")
        #expect(library.conflicts == [url])
        #expect(self.recorder.events.contains(.conflict(url)) == true)
        #expect(self.text(of: url, in: library) == "# x\n" + Self.withID + "mine")
        #expect(self.recordExists(for: url) == true)
        // Quitting without a decision keeps both texts for the next launch.
        await library.shutDown()
        #expect(try self.notes.read("a.org") == "#+TITLE: Anderes\n")
        let again = await self.relaunch()
        #expect(again.conflicts == [url])
        #expect(self.text(of: url, in: again) == "# x\n" + Self.withID + "mine")
        await again.shutDown()
    }

    @Test(arguments: [true, false])
    func aConflictSurvivesQuittingAndCanBeSettledLater(keepingEdits: Bool) async throws {
        let url = try self.notes.write("a.org", Self.withID)
        let quit = self.makeLibrary()
        _ = try await self.edit(url, in: quit, typing: "mine")
        try self.notes.write("a.org", Self.withID + "theirs")
        await quit.shutDown()

        let library = await self.relaunch()
        #expect(library.conflicts == [url])
        #expect(try self.notes.read("a.org") == Self.withID + "theirs")
        #expect(self.text(of: url, in: library) == Self.withID + "mine")
        _ = await library.resolveConflict(in: url, keepingEdits: keepingEdits)
        await library.save(url)
        #expect(try self.notes.read("a.org") == Self.withID + (keepingEdits == true ? "mine" : "theirs"))
        #expect(library.openNotes.isEmpty == true)
        #expect(await waitUntil { self.recordExists(for: url) == false })
        await library.shutDown()
    }

    // MARK: - Closing

    /// Lets neither notes nor recovery records be written, or both again.
    func block(_ isBlocked: Bool) throws {
        try self.notes.setPermissions(isBlocked == true ? 0o555 : 0o755)
        try FileManager.default.setAttributes([.posixPermissions: isBlocked == true ? 0o555 : 0o755], ofItemAtPath: self.recovery.url.path(percentEncoded: false))
    }

    /// Puts a text at the end of the note, as the editor does.
    func insert(_ text: String, into url: URL, of library: NotesLibrary) {
        let end = library.live.session.documents[url]?.text.utf8Count ?? 0
        #expect(library.replace(end ..< end, with: text, in: url).isEmpty == false)
    }

    /// Two open notes, the first with an edit that isn't saved yet.
    func openTwo() async throws -> (library: NotesLibrary, first: URL, second: URL) {
        let urls = try ["a.org", "b.org"].map { try self.notes.write($0, Self.withID.replacing("Einkauf", with: $0)) }
        let library = self.makeLibrary()
        await library.scan()
        for url in urls {
            _ = try await library.openView(on: url)
        }
        self.insert("# 1\n", into: urls[0], of: library)
        return (library, urls[0], urls[1])
    }

    /// Runs `work` once, right after the first note was saved.
    func afterTheFirstSave(of library: NotesLibrary, _ work: @escaping () -> Void) {
        var isFirst = true
        library.onEvent = { event in
            self.recorder.record(event)
            if case .indexed = event, isFirst == true {
                isFirst = false
                work()
            }
        }
    }

    @Test func aLateEditIsSavedBeforeTheLibraryCloses() async throws {
        let (library, first, second) = try await self.openTwo()
        self.afterTheFirstSave(of: library) {
            self.insert("# 2\n", into: first, of: library)
            self.insert("# 2\n", into: second, of: library)
        }
        let isClosed = await library.close { _ in
            Issue.record("nothing to ask about")
            return false
        }
        #expect(isClosed == true)
        #expect(library.isClosed == true)
        #expect(try self.notes.read("a.org").hasSuffix("# 1\n# 2\n") == true)
        #expect(try self.notes.read("b.org").hasSuffix("# 2\n") == true)
        await library.shutDown()
    }

    /// The first check went well, and then neither the file nor the record can be written.
    @Test(arguments: [true, false])
    func aLateEditThatWouldBeLostIsAskedAbout(isGivenUp: Bool) async throws {
        let (library, first, second) = try await self.openTwo()
        self.afterTheFirstSave(of: library) {
            self.insert("# 2\n", into: second, of: library)
            try? self.block(true)
        }
        var asked: [[URL: NoteSaveOutcome]] = []
        let isClosed = await library.close { unsaved in
            asked.append(unsaved)
            return isGivenUp
        }
        #expect(isClosed == isGivenUp)
        #expect(library.isClosed == isGivenUp)
        #expect(asked.count == 1)
        #expect(asked.first?.keys.map(\.self) == [second])
        #expect(asked.first?.values.allSatisfy(\.isAtRisk) == true)
        try self.block(false)
        if isGivenUp == false {
            // Everything goes on, with both texts.
            self.insert("# 3\n", into: first, of: library)
            #expect(await library.close { _ in false } == true)
            #expect(try self.notes.read("a.org").hasSuffix("# 1\n# 3\n") == true)
            #expect(try self.notes.read("b.org").hasSuffix("# 2\n") == true)
        }
        await library.shutDown()
    }

    /// An answer is about the text there was then: a note edited meanwhile is asked about again, and no other.
    @Test func eachTextIsAskedAboutOnce() async throws {
        let (library, first, second) = try await self.openTwo()
        try self.block(true)
        var asked: [[URL]] = []
        let isClosed = await library.close { unsaved in
            asked.append(unsaved.keys.map(\.self))
            if asked.count < 3 {
                self.insert("# \(asked.count + 1)\n", into: asked.count == 1 ? second : first, of: library)
            }
            return true
        }
        #expect(isClosed == true)
        #expect(asked == [[first], [second], [first]])
        try self.block(false)
        await library.shutDown()
    }

    /// A file that disappears while the user is asked about another note is written again, as always.
    @Test func whatHappensOnDiskDuringTheQuestionCountsToo() async throws {
        let (library, _, second) = try await self.openTwo()
        try self.notes.setPermissions(0o555)
        let isClosed = await library.close { _ in
            try? self.notes.setPermissions(0o755)
            try? self.notes.remove("b.org")
            await self.report(second, to: library)
            return true
        }
        #expect(isClosed == true)
        #expect(try self.notes.read("b.org") == Self.withID.replacing("Einkauf", with: "b.org"))
        await library.shutDown()
    }

    @Test func changesUnderWayAreFinishedFirst() async throws {
        let (library, _, second) = try await self.openTwo()
        let third = try self.notes.write("c.org", Self.withID)
        await self.report(third, to: library)
        let changes = [second, third].map { url in Task { try await library.setTrashed(true, in: url) } }
        while library.live.session.documents[second]?.text.string.contains("@Trash") == false {
            await Task.yield()
        }
        #expect(await library.close { _ in false } == true)
        for change in changes {
            try await change.value
        }
        for name in ["b.org", "c.org"] {
            #expect(try self.notes.read(name).contains("@Trash") == true)
        }
        await library.shutDown()
    }

    @Test func aClosedLibraryTakesNoMoreChanges() async throws {
        let (library, url, _) = try await self.openTwo()
        let view = try await library.openView(on: url)
        #expect(await library.close { _ in false } == true)
        let text = self.text(of: url, in: library)
        #expect(library.replace(0 ..< 0, with: "x", in: url).isEmpty == true)
        #expect(library.setTitle("x", in: url).isEmpty == true)
        #expect(try library.perform(.type("x"), in: view).isEmpty == true)
        #expect(await library.resolveConflict(in: url, keepingEdits: true).isEmpty == true)
        #expect(await library.createNote(text: "x", fileName: NoteFileName(date: .now, title: "x")) == nil)
        await #expect(throws: LibraryError.closed) {
            try await library.setTrashed(true, in: url)
        }
        await #expect(throws: LibraryError.closed) {
            try await library.toggleCheckbox(in: url, at: 0)
        }
        await #expect(throws: LibraryError.closed) {
            try await library.recycle(url, at: DiskVersion("1"), with: RecyclerSpy())
        }
        #expect(LibraryError.closed.reason == nil)
        #expect(self.text(of: url, in: library) == text)
        await library.shutDown()
        #expect(library.live.isDirty(url) == false)
    }

    /// The library of the next folder uses the same records, so nothing of the old one may write there afterwards.
    @Test func nothingIsRecordedAfterShuttingDown() async throws {
        let (library, url, _) = try await self.openTwo()
        try self.notes.setPermissions(0o555)
        await library.shutDown()
        #expect(self.recordExists(for: url) == true)
        let store = RecoveryStore(directory: self.recovery.url)
        store.remove(for: url)
        await store.finish()
        try await Task.sleep(for: .milliseconds(100))
        #expect(self.recordExists(for: url) == false)
        try self.notes.setPermissions(0o755)
    }

    // MARK: - Spellings that only differ in their bytes

    /// The same characters with as many bytes, and with more.
    nonisolated static let spellings = [("\u{E9}a\u{301}\n", "e\u{301}\u{E1}\n"), ("\u{E9}\n", "e\u{301}\n")]

    func bytes(_ url: URL) throws -> Data {
        return try Data(contentsOf: url)
    }

    /// Nobody knows which one is right, so both are there until the user chooses, however often the app starts.
    @Test(arguments: Self.spellings, [true, false])
    func bothSpellingsSurviveUntilOneIsChosen(texts: (disk: String, unsaved: String), keepingEdits: Bool) async throws {
        let url = try self.notes.write("a.org", texts.disk)
        await RecoveryStore.leave(RecoveryRecord(document: url, baseDigest: nil, text: texts.unsaved), in: self.recovery.url)
        for _ in 0 ..< 2 {
            let library = await self.relaunch()
            #expect(library.conflicts == [url])
            await library.closeView(try await library.openView(on: url))
            #expect(self.text(of: url, in: library)?.isIdentical(to: texts.unsaved) == true)
            await library.shutDown()
            #expect(try self.bytes(url) == Data(texts.disk.utf8))
            #expect(self.recordExists(for: url) == true)
        }
        let library = await self.relaunch()
        _ = await library.resolveConflict(in: url, keepingEdits: keepingEdits)
        await library.shutDown()
        #expect(try self.bytes(url) == Data((keepingEdits == true ? texts.unsaved : texts.disk).utf8))
        #expect(self.recordExists(for: url) == false)
    }

    @Test(arguments: Self.spellings)
    func anotherSpellingIsSavedAndReloaded(first: String, second: String) async throws {
        let header = ":PROPERTIES:\n:ID: x\n:END:\n"
        let url = try self.notes.write("a.org", header + first)
        let library = self.makeLibrary()
        await library.scan()
        let view = try await library.openView(on: url)
        let start = header.utf8.count
        _ = library.replace(start ..< start + first.utf8.count, with: second, in: url)
        #expect(await library.save(url) == .saved)
        #expect(try self.bytes(url) == Data((header + second).utf8))
        // Another app changes it back, first with nothing unsaved, then with an edit.
        try self.notes.write("a.org", header + first)
        await self.report(url, to: library)
        #expect(self.text(of: url, in: library)?.isIdentical(to: header + first) == true)
        #expect(library.live.recoveryJournal(for: url)?.baseDigest == NoteFiles.version(of: Data((header + first).utf8)).value)
        _ = library.replace(start ..< start + first.utf8.count, with: second, in: url)
        try self.notes.write("a.org", header + first + "!")
        await self.report(url, to: library)
        #expect(library.conflicts == [url])
        await library.closeView(view)
        await library.shutDown()
    }

    /// Saving unsaved edits that only differ in the spelling, after a crash.
    @Test(arguments: Self.spellings)
    func anotherSpellingSurvivesACrash(disk: String, unsaved: String) async throws {
        let url = try self.notes.write("a.org", disk)
        await RecoveryStore.leave(RecoveryRecord(document: url, baseDigest: NoteFiles.version(of: Data(disk.utf8)).value, text: unsaved), in: self.recovery.url)
        let library = await self.relaunch()
        await library.shutDown()
        #expect(try self.bytes(url).suffix(unsaved.utf8.count) == Data(unsaved.utf8))
        #expect(self.recordExists(for: url) == false)
    }

    // MARK: - Edits that are taken back during a conflict

    enum Ending: CaseIterable {
        case save, close, quit, event
    }

    /// Nothing is unsaved then, so the note is what the file says, and the choice is gone.
    @Test(arguments: Ending.allCases)
    func withoutEditsAConflictTakesTheFile(ending: Ending) async throws {
        let old = Self.withID
        let new = Self.withID.replacing("Milch", with: "Brot")
        let url = try self.notes.write("a.org", old)
        let library = self.makeLibrary()
        await library.scan()
        let view = try await self.edit(url, in: library, typing: "mine")
        #expect(await waitUntil { self.recordExists(for: url) })
        try self.notes.write("a.org", new)
        await self.report(url, to: library)
        #expect(library.conflicts == [url])
        _ = library.replace(old.utf8.count ..< old.utf8.count + 4, with: "", in: url)
        #expect(library.live.isDirty(url) == false)
        var expected = new
        switch ending {
            case .save:
                #expect(await library.save(url) == .saved)
                #expect(self.text(of: url, in: library) == new)
            case .close:
                #expect(await library.closeView(view) == .saved)
                #expect(library.openNotes.isEmpty == true)
            case .quit:
                await library.shutDown()
            case .event:
                // The other app writes once more before the note is saved.
                expected = new + "Mehr\n"
                try self.notes.write("a.org", expected)
                await self.report(url, to: library)
                #expect(self.text(of: url, in: library) == expected)
        }
        #expect(self.recorder.events.last == .conflict(url))
        #expect(library.conflicts.isEmpty == true)
        #expect(library.live.fileKey(for: url).flatMap { library.live.workspace.files[$0]?.tree.source } == expected)
        await library.shutDown()
        #expect(try self.notes.read("a.org") == expected)
        #expect(self.recordExists(for: url) == false)
        let next = await self.relaunch()
        #expect(next.openNotes.isEmpty == true)
        #expect(next.live.fileKey(for: url).flatMap { next.live.workspace.files[$0]?.tree.source } == expected)
        await next.shutDown()
    }

    @Test func openingClosingAndEditingKeepAnUnsettledText() async throws {
        let url = try self.notes.write("a.org", Self.withID)
        try await self.crash(editing: url, typing: "mine")
        try self.notes.write("a.org", Self.withID + "changed in Emacs")
        let library = await self.relaunch()
        // The note opens with the unsaved text, not the file's, and closing it settles nothing.
        await library.closeView(try await library.openView(on: url))
        #expect(library.conflicts == [url])
        #expect(self.recordExists(for: url) == true)
        await library.closeView(try await self.edit(url, in: library, typing: "!"))
        await library.shutDown()
        #expect(try self.notes.read("a.org") == Self.withID + "changed in Emacs")
        let again = await self.relaunch()
        #expect(self.text(of: url, in: again) == Self.withID + "mine!")
        await again.shutDown()
    }

    @Test func recordsOfAnotherFolderAreLeftAlone() async throws {
        let elsewhere = URL(filePath: "/tmp/elsewhere/a.org")
        await RecoveryStore.leave(RecoveryRecord(document: elsewhere, baseDigest: nil, text: "x"), in: self.recovery.url)
        let library = await self.relaunch()
        #expect(library.openNotes.isEmpty == true)
        #expect(self.recordExists(for: elsewhere) == true)
        await library.shutDown()
    }
}
