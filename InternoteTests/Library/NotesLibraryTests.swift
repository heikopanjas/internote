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
        #expect(library.setKeyword(NoteSharing.keyword, to: nil, in: url).isEmpty == true)
        #expect(self.text(of: url, in: library) == Self.withoutID)
        #expect(library.setKeyword(NoteSharing.keyword, to: "private", in: url).count == 2)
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

    // MARK: - Ticking

    static let drawer = ":PROPERTIES:\n:ID: x\n:END:\n"
    static let groceries = Self.drawer + "* Groceries [1/3]\n- [X] Bread\n- [ ] Milk\n- [-] Fruit [0/1]\n  - [ ] Apples\n* TODO Call back\n"

    func offset(of marker: String, in text: String) throws -> Int {
        let range = try #require(text.range(of: marker))
        return text.utf8.distance(from: text.startIndex, to: range.lowerBound)
    }

    @Test func tickingAClosedNoteChangesOnlyTheCheckboxAndItsCounters() async throws {
        let url = try self.notes.write("list.org", Self.groceries)
        let library = self.makeLibrary()
        await library.scan()
        try await library.toggleTodo(in: url, at: try self.offset(of: "[ ] Milk", in: Self.groceries))
        #expect(try self.notes.read("list.org") == Self.groceries.replacingOccurrences(of: "[1/3]", with: "[2/3]").replacingOccurrences(of: "[ ] Milk", with: "[X] Milk"))
        try await library.toggleTodo(in: url, at: try self.offset(of: "[ ] Apples", in: Self.groceries))
        #expect(try self.notes.read("list.org").contains("- [X] Fruit [1/1]\n  - [X] Apples") == true)
        #expect(self.recorder.events.last == .indexed(url))
        #expect(library.openNotes.isEmpty == true)
    }

    @Test func tickingATodoHeadingFlipsItsKeyword() async throws {
        let url = try self.notes.write("list.org", Self.groceries)
        let library = self.makeLibrary()
        await library.scan()
        let keyword = try self.offset(of: "TODO", in: Self.groceries)
        try await library.toggleTodo(in: url, at: keyword)
        #expect(try self.notes.read("list.org").hasSuffix("* DONE Call back\n") == true)
        try await library.toggleTodo(in: url, at: keyword)
        #expect(try self.notes.read("list.org") == Self.groceries)
    }

    @Test(arguments: ["* NEXT Plan\n", "* TODO Call\n", "Plain text\n"])
    func placesWithoutAnythingToTickThrow(source: String) async throws {
        let url = try self.notes.write("a.org", source)
        let library = self.makeLibrary()
        await library.scan()
        await #expect(throws: WorkspaceError.self) {
            try await library.toggleTodo(in: url, at: source.hasPrefix("* TODO") ? 3 : 2)
        }
        #expect(try self.notes.read("a.org") == source)
    }

    @Test func unknownNotesThrow() async throws {
        let library = self.makeLibrary()
        let outside = URL(filePath: "/elsewhere/a.org")
        await #expect(throws: LibraryError.unknownNote(outside)) {
            try await library.toggleTodo(in: outside, at: 0)
        }
        let missing = self.notes.url("missing.org")
        await #expect(throws: LibraryError.unknownNote(missing)) {
            try await library.toggleTodo(in: missing, at: 0)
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

    @Test func theFirstTickOrDeletionBringsAnID() async throws {
        let library = self.makeLibrary()
        let list = try self.notes.write("list.org", "- [ ] eins\n- [ ] zwei\n")
        let note = try self.notes.write("note.org", "Text\n")
        let open = try self.notes.write("open.org", ":PROPERTIES:\n:CREATED: x\n:END:\n- [ ] eins\n")
        await library.scan()
        // Putting back a note that isn't deleted changes nothing, so it brings no ID either.
        try await library.setTrashed(false, in: note)
        #expect(try self.notes.read("note.org") == "Text\n")
        let version = try #require(self.notes.version("list.org"))
        try await library.toggleTodo(in: list, at: 2, of: version)
        // The drawer above moved the second item, which its row doesn't know yet.
        try await library.toggleTodo(in: list, at: 13, of: version)
        try await library.setTrashed(true, in: note)
        _ = try await library.openView(on: open)
        try await library.toggleTodo(in: open, at: 37)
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
                try await library.recycle(url, with: recycler)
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
        try await library.recycle(url, with: recycler)
        #expect(recycler.recycled == [url])
        #expect(library.noteCount == 0)
        #expect(self.recorder.events.last == .removed(url))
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

    @Test func changedNotesAreReindexedInsteadOfEdited() async throws {
        let url = try self.notes.write("list.org", Self.groceries)
        let library = self.makeLibrary()
        await library.scan()
        try self.notes.write("list.org", "- [ ] Changed in Emacs\n" + Self.groceries)
        await #expect(throws: LibraryError.noteChanged(url)) {
            try await library.toggleTodo(in: url, at: try self.offset(of: "[ ] Milk", in: Self.groceries))
        }
        #expect(try self.notes.read("list.org").hasPrefix("- [ ] Changed in Emacs") == true)
        #expect(library.live.diskVersion(of: url) == self.notes.version("list.org"))
    }

    @Test func removedNotesLeaveTheIndexInsteadOfBeingWritten() async throws {
        let url = try self.notes.write("list.org", Self.groceries)
        let library = self.makeLibrary()
        await library.scan()
        try self.notes.remove("list.org")
        await #expect(throws: LibraryError.noteChanged(url)) {
            try await library.toggleTodo(in: url, at: try self.offset(of: "[ ] Milk", in: Self.groceries))
        }
        #expect(self.recorder.events.last == .removed(url))
    }

    @Test func overlappingTicksInAClosedNoteBothCount() async throws {
        let url = try self.notes.write("list.org", Self.drawer + "- [ ] eins\n- [ ] zwei\n- [ ] drei\n")
        let start = Self.drawer.utf8.count
        let library = self.makeLibrary()
        await library.scan()
        async let first: Void = library.toggleTodo(in: url, at: start + 2)
        async let second: Void = library.toggleTodo(in: url, at: start + 13)
        async let third: Void = library.toggleTodo(in: url, at: start + 24)
        _ = try await (first, second, third)
        #expect(try self.notes.read("list.org") == Self.drawer + "- [X] eins\n- [X] zwei\n- [X] drei\n")
    }

    /// A note with an ID and two items of the same name, the offsets of their boxes, and the version the sidebar's rows have.
    func twins(in library: NotesLibrary) async throws -> (url: URL, offsets: [Int], version: DiskVersion) {
        let header = Self.drawer
        let url = try self.notes.write("list.org", header + "- [ ] Milch\n- [ ] Milch\n")
        await library.scan()
        return (url, [header.utf8.count + 2, header.utf8.count + 14], try #require(self.notes.version("list.org")))
    }

    @Test(arguments: [false, true])
    func aRowTicksTheItemItShowsThoughTheTextMoved(isSaved: Bool) async throws {
        let library = self.makeLibrary()
        let (url, offsets, version) = try await self.twins(in: library)
        let view = try await library.openView(on: url)
        // A new item above, typed in several edits, and the row still has the old offset.
        for (index, character) in "- [ ] Milch\n".utf8.enumerated() {
            _ = library.replace(offsets[0] - 2 + index ..< offsets[0] - 2 + index, with: String(decoding: [character], as: UTF8.self), in: url)
        }
        if isSaved == true {
            await library.save(url)
            await library.closeView(view)
        }
        try await library.toggleTodo(in: url, at: offsets[1], of: version)
        #expect(try self.notes.read("list.org").hasSuffix("- [ ] Milch\n- [ ] Milch\n- [X] Milch\n") == true)
        try await library.toggleTodo(in: url, at: offsets[0], of: version)
        #expect(try self.notes.read("list.org").hasSuffix("- [ ] Milch\n- [X] Milch\n- [X] Milch\n") == true)
    }

    @Test func rowsStayUsableAcrossSeveralTicks() async throws {
        let url = try self.notes.write("list.org", Self.drawer + "- [ ] Kopf [9/11]\n  - [ ] a\n  - [ ] b\n" + String(repeating: "  - [X] c\n", count: 9))
        let library = self.makeLibrary()
        await library.scan()
        let version = try #require(self.notes.version("list.org"))
        // The first tick makes the counter a byte longer, which moves the second item.
        try await library.toggleTodo(in: url, at: Self.drawer.utf8.count + 22, of: version)
        try await library.toggleTodo(in: url, at: Self.drawer.utf8.count + 32, of: version)
        #expect(try self.notes.read("list.org").hasPrefix(Self.drawer + "- [X] Kopf [11/11]\n  - [X] a\n  - [X] b\n") == true)
    }

    @Test func aRowOfAnotherTextIsRefused() async throws {
        let library = self.makeLibrary()
        let (url, offsets, version) = try await self.twins(in: library)
        await #expect(throws: LibraryError.noteChanged(url)) {
            try await library.toggleTodo(in: url, at: offsets[0], of: DiskVersion("older"))
        }
        // The item itself was replaced.
        _ = try await library.openView(on: url)
        _ = library.replace(offsets[0] - 2 ..< offsets[1] - 2, with: "", in: url)
        await #expect(throws: LibraryError.noteChanged(url)) {
            try await library.toggleTodo(in: url, at: offsets[0], of: version)
        }
        await library.save(url)
        await #expect(throws: LibraryError.noteChanged(url)) {
            try await library.toggleTodo(in: url, at: offsets[0], of: version)
        }
        // Another app changed the file, so nothing tells where the item went.
        try self.notes.write("list.org", "- [ ] Neu\n" + (try self.notes.read("list.org")))
        await self.report(url, to: library)
        await #expect(throws: LibraryError.noteChanged(url)) {
            try await library.toggleTodo(in: url, at: offsets[1], of: version)
        }
        #expect(try self.notes.read("list.org").contains("[X]") == false)
    }

    @Test func aTickAndOpeningTheNoteDoNotOverlap() async throws {
        let url = try self.notes.write("list.org", Self.drawer + "- [ ] eins\n")
        let library = self.makeLibrary()
        await library.scan()
        async let tick: Void = library.toggleTodo(in: url, at: Self.drawer.utf8.count + 2)
        async let view = library.openView(on: url)
        _ = try await (tick, view)
        #expect(self.text(of: url, in: library) == Self.drawer + "- [X] eins\n")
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
            try await library.toggleTodo(in: url, at: try self.offset(of: "[ ] Milk", in: Self.groceries))
        }
        #expect(try self.notes.read("list.org") == Self.groceries)
        try self.notes.setPermissions(0, of: "list.org")
        await #expect(throws: LibraryError.self) {
            try await library.toggleTodo(in: url, at: try self.offset(of: "[ ] Milk", in: Self.groceries))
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
        try await library.toggleTodo(in: url, at: try self.offset(of: "[ ] Milk", in: current))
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
        #expect(self.recorder.events == [.indexed(url)])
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
        #expect(self.recorder.events == [.conflict(url), .conflict(url)])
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
            try await library.toggleTodo(in: url, at: 2)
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
        #expect(self.recorder.events == [.indexed(url), .conflict(url)])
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
