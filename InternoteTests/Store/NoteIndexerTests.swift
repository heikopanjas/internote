import Foundation
import IntertextHost
import Testing

@testable import Internote

@MainActor
struct NoteIndexerTests {
    static let note = ":PROPERTIES:\n:ID: a\n:END:\n#+TITLE: Einkauf\n#+CATEGORY: Haushalt\n\n- [ ] Milch\n"

    let notes: NoteFolder
    let recovery: TemporaryFolder

    init() throws {
        self.notes = try NoteFolder()
        self.recovery = try TemporaryFolder()
    }

    var indexFile: URL {
        return self.recovery.url.appending(path: "index.sqlite")
    }

    func make(failure: IndexFailure = IndexFailure()) throws -> (NotesLibrary, NoteIndexer) {
        let library = NotesLibrary(folder: self.notes.url, configuration: .testing(recovery: self.recovery.url))
        let store = try NoteIndexStore(url: self.indexFile, willUse: failure.check)
        let indexer = NoteIndexer(library: library, store: store, retryDelay: .milliseconds(20))
        library.onEvent = indexer.handle
        return (library, indexer)
    }

    @Test func startingTheLibraryFillsTheIndex() async throws {
        try self.notes.write("a.org", Self.note)
        try self.notes.write("sub/b.org", "Zweite Notiz\n")
        let (library, indexer) = try self.make()
        var changes = 0
        indexer.onChange = { changes += 1 }
        await library.start()
        await indexer.reconcile()
        let rows = try await indexer.store.notes(in: .all)
        #expect(Set(rows.map(\.path)) == ["a.org", "sub/b.org"])
        #expect(rows.first { $0.path == "a.org" }?.title == "Einkauf")
        #expect(try await indexer.store.counts().contexts == [NameCount(name: "Haushalt", count: 1)])
        #expect(changes == 2)
        // Nothing is new now, so no list has to load again.
        await library.scan()
        await library.handle([FileWatcher.Event(url: self.notes.url("a.org"), needsRescan: false)])
        await indexer.reconcile()
        #expect(changes == 2)
        await library.shutDown()
        await indexer.shutDown()
    }

    @Test func wordsInTablesAreFound() async throws {
        try self.notes.write("a.org", "Vergleich\n\n| App | *Dimble* |\n|---+---|\n| Ice | offen |\n")
        let (library, indexer) = try self.make()
        await library.scan()
        await indexer.flush()
        for word in ["dimble", "offen"] {
            #expect(try await indexer.store.search(word, in: .all).map(\.path) == ["a.org"])
        }
    }

    /// Everything the index holds about the notes, in a stable order.
    func dump(_ store: NoteIndexStore) async throws -> [String] {
        let notes = try await store.notes(in: .all).map { "\($0)" }.sorted()
        let counts = "\(try await store.counts())"
        let search = try await store.search("milch", in: .all).map(\.path)
        return notes + [counts] + search
    }

    @Test func deletingTheIndexRebuildsTheSameRows() async throws {
        try self.notes.write("a.org", Self.note)
        try self.notes.write("sub/b.org", "#+FILETAGS: :x:\n* TODO Call\n- [X] Done\n")
        let (first, firstIndexer) = try self.make()
        await first.start()
        await firstIndexer.reconcile()
        let before = try await self.dump(firstIndexer.store)
        await first.shutDown()
        await firstIndexer.shutDown()

        let library = NotesLibrary(folder: self.notes.url, configuration: .testing(recovery: self.recovery.url))
        let store = try NoteIndexStore(url: self.recovery.url.appending(path: "index.sqlite"), discardingExisting: true)
        #expect(try await store.paths().isEmpty == true)
        let indexer = NoteIndexer(library: library, store: store)
        library.onEvent = indexer.handle
        await library.start()
        await indexer.reconcile()
        #expect(try await self.dump(store) == before)
        #expect(before.count > 3)
        await library.shutDown()
        await indexer.shutDown()
    }

    @Test func reconcilingDropsNotesThatLeftWhileTheAppWasClosed() async throws {
        try self.notes.write("a.org", Self.note)
        let (library, indexer) = try self.make()
        try await indexer.store.upsert(NoteRecord.testing(path: "gone.org"))
        await library.start()
        await indexer.reconcile()
        #expect(try await indexer.store.paths() == ["a.org"])
        await library.shutDown()
        await indexer.shutDown()
    }

    @Test func savedEditsAndRemovalsReachTheIndex() async throws {
        let url = try self.notes.write("a.org", Self.note)
        let (library, indexer) = try self.make()
        await library.start()
        let view = try await library.openView(on: url)
        _ = try library.perform(.move(.documentEnd, extending: false), in: view)
        _ = try library.perform(.type("- [ ] Brot\n"), in: view)
        await library.save(url)
        await indexer.flush()
        #expect(try await indexer.store.search("brot", in: .all).map(\.path) == ["a.org"])
        await library.closeView(view)
        try self.notes.remove("a.org")
        await library.handle([FileWatcher.Event(url: url, needsRescan: false)])
        await indexer.flush()
        #expect(try await indexer.store.paths().isEmpty == true)
        await library.shutDown()
        await indexer.shutDown()
    }

    @Test func eventsWithoutANoteChangeNothing() async throws {
        let (library, indexer) = try self.make()
        indexer.handle(.conflict(self.notes.url("a.org")))
        indexer.handle(.indexed(self.notes.url("missing.org")))
        indexer.handle(.removed(URL(filePath: "/elsewhere/a.org")))
        await indexer.flush()
        #expect(try await indexer.store.paths().isEmpty == true)
        _ = library
        await indexer.shutDown()
    }

    @Test func shuttingDownClosesTheIndex() async throws {
        let (library, indexer) = try self.make()
        await indexer.shutDown()
        await #expect(throws: SQLiteError.closed) {
            _ = try await indexer.store.paths()
        }
        // Neither waits for a queue that nobody works on anymore.
        await indexer.reconcile()
        await indexer.flush()
        _ = library
    }

    @Test func reconcilingKeepsNotesThatCannotBeRead() async throws {
        try self.notes.write("sub/a.org", Self.note)
        let (first, firstIndexer) = try self.make()
        await first.start()
        await firstIndexer.reconcile()
        await first.shutDown()
        await firstIndexer.shutDown()
        try self.notes.setPermissions(0, of: "sub")
        let (library, indexer) = try self.make()
        await library.start()
        await indexer.reconcile()
        try self.notes.setPermissions(0o755, of: "sub")
        #expect(library.noteCount == 0)
        #expect(try await indexer.store.paths() == ["sub/a.org"])
        await library.shutDown()
        await indexer.shutDown()
    }

    /// Every stored column of an index.
    func contents(of url: URL) throws -> [String] {
        let connection = try SQLiteConnection(url: url)
        return try [
            "SELECT path || '|' || ifnull(id, '-') || '|' || title || '|' || disk_version || '|' || is_trashed || '|' || ifnull(sharing, '-') || '|' || created || '|' || modified FROM notes",
            "SELECT path || '|' || key || '|' || name FROM note_tags", "SELECT path || '|' || key || '|' || name FROM note_contexts",
            "SELECT path || '|' || title || '|' || body || '|' || tags FROM notes_fts"
        ].flatMap { sql in
            return try connection.query(sql) { $0.text(0) }.sorted()
        }
    }

    /// Whether the running index is the one a new start would build from the same files.
    func isUpToDate(_ indexer: NoteIndexer) async throws -> Bool {
        await indexer.flush()
        let fresh = self.recovery.url.appending(path: "\(UUID().uuidString).sqlite")
        let library = NotesLibrary(folder: self.notes.url, configuration: .testing(recovery: self.recovery.url.appending(path: "none")))
        let other = NoteIndexer(library: library, store: try NoteIndexStore(url: fresh))
        library.onEvent = other.handle
        await library.scan()
        await other.flush()
        let expected = try self.contents(of: fresh)
        let isSame = try self.contents(of: self.indexFile) == expected
        await other.shutDown()
        return isSame && expected.isEmpty == false
    }

    /// Another app changed the note, and it is opened before anyone noticed. Whichever comes first, the index has the new text.
    @Test(arguments: ["watcher first", "open first", "closed at once", "edited", "during the scan"])
    func openingANoteTellsTheIndexToo(order: String) async throws {
        let url = try self.notes.write("b.org", ":PROPERTIES:\n:ID: b\n:END:\n#+TITLE: Old\n\nAlt\n")
        let (library, indexer) = try self.make()
        await library.scan()
        await indexer.flush()
        try self.notes.write("b.org", ":PROPERTIES:\n:ID: neu\n:END:\n#+TITLE: Updated\n#+FILETAGS: :tag:\n#+INTERNOTE_SHARING: private\n\nWorte\n")
        if order == "watcher first" {
            await library.handle([FileWatcher.Event(url: url, needsRescan: false)])
        }
        async let scan: Void = order == "during the scan" ? library.scan() : ()
        let view = try await library.openView(on: url)
        if order == "edited" {
            // What isn't saved yet is not in the file, and the row is about the file.
            let end = try #require(library.live.session.documents[url]?.text.utf8Count)
            _ = library.replace(end ..< end, with: "mehr\n", in: url)
        }
        else if order == "closed at once" {
            await library.closeView(view)
        }
        await scan
        await library.scan()
        #expect(try await self.isUpToDate(indexer) == true)
        #expect(try await indexer.store.search("worte", in: .tag("tag")).map(\.title) == ["Updated"])
        #expect(NoteLinks(library: library).target(of: "id:neu", from: nil) == .note(url, place: nil))
        await library.shutDown()
        #expect(try await self.isUpToDate(indexer) == true)
        await indexer.shutDown()
    }

    /// Edits that are taken back during a conflict leave the file's text, in the index too.
    @Test(arguments: [true, false])
    func theIndexTakesTheFileOnceTheEditsAreGone(isClosed: Bool) async throws {
        let url = try self.notes.write("a.org", Self.note)
        let (library, indexer) = try self.make()
        await library.scan()
        let view = try await library.openView(on: url)
        let end = Self.note.utf8.count
        _ = library.replace(end ..< end, with: "mine", in: url)
        try self.notes.write("a.org", Self.note.replacing("Einkauf", with: "Neu"))
        await library.handle([FileWatcher.Event(url: url, needsRescan: false)])
        _ = library.replace(end ..< end + 4, with: "", in: url)
        _ = isClosed == true ? await library.closeView(view) : await library.save(url)
        #expect(try await self.isUpToDate(indexer) == true)
        #expect(try await indexer.store.notes(in: .all).map(\.title) == ["Neu"])
        await library.shutDown()
        await indexer.shutDown()
    }

    @Test func theIndexIsWhatTheFilesSay() async throws {
        let url = try self.notes.write("a.org", Self.note)
        let list = try self.notes.write("list.org", "- [ ] eins\n- [ ] zwei\n")
        let (library, indexer) = try self.make()
        await library.start()
        // Without an ID in the file there is none in the index.
        #expect(try await self.isUpToDate(indexer) == true)
        let listView = try await library.openView(on: list)
        try await library.toggleCheckbox(in: list, at: 2)
        await library.closeView(listView)
        #expect(try await self.isUpToDate(indexer) == true)
        try await library.setTrashed(true, in: list)
        #expect(try await self.isUpToDate(indexer) == true)

        // The strictest of several counts, and what isn't known is private.
        for (source, expected) in [("#+INTERNOTE_SHARING: public\n", NoteSharing.public), ("#+INTERNOTE_SHARING: public\n#+INTERNOTE_SHARING: pubic\n", .private)] {
            try self.notes.write("sharing.org", source)
            await library.scan()
            #expect(try await self.isUpToDate(indexer) == true)
            #expect(try await indexer.store.notes(in: .all).first { $0.path == "sharing.org" }?.sharing == expected)
        }
        try self.notes.remove("sharing.org")
        await library.scan()

        // Taking the file in a conflict.
        let view = try await library.openView(on: url)
        let edit = { (text: String) in
            let end = library.live.session.documents[url]?.text.utf8Count ?? 0
            _ = library.replace(end ..< end, with: text, in: url)
        }
        edit("mine\n")
        try self.notes.write("a.org", Self.note.replacing("Einkauf", with: "Anders") + "- [ ] Brot\n")
        await library.save(url)
        #expect(library.conflicts == [url])
        _ = await library.resolveConflict(in: url, keepingEdits: false)
        #expect(try await self.isUpToDate(indexer) == true)
        #expect(try await indexer.store.notes(in: .all).map(\.title) == ["Anders"])

        // Another app writes just the unsaved text.
        edit("gleich\n")
        try self.notes.write("a.org", try #require(library.live.session.documents[url]?.text.string))
        await library.handle([FileWatcher.Event(url: url, needsRescan: false)])
        #expect(try await self.isUpToDate(indexer) == true)

        // Typing goes on while the note is written: the index never has words that aren't on disk.
        edit("erstens\n")
        let save = Task { await library.save(url) }
        // The save starts and waits for the disk, which comes back to the main actor only after this edit.
        await Task.yield()
        edit("zweitens\n")
        _ = await save.value
        await indexer.flush()
        #expect(try await indexer.store.search("zweitens", in: .all).isEmpty == true)
        await library.save(url)
        #expect(try await self.isUpToDate(indexer) == true)

        // The same, but what was typed meanwhile is taken back: the next save has nothing to write and still brings the index along.
        edit("drittens\n")
        let second = Task { await library.save(url) }
        await Task.yield()
        edit("x")
        _ = await second.value
        let end = library.live.session.documents[url]?.text.utf8Count ?? 1
        _ = library.replace(end - 1 ..< end, with: "", in: url)
        #expect(library.live.isDirty(url) == false)
        await library.save(url)
        #expect(try await self.isUpToDate(indexer) == true)
        #expect(try await indexer.store.search("drittens", in: .all).count == 1)
        await library.closeView(view)
        await library.shutDown()
        await indexer.shutDown()
    }

    /// What was typed during a save is taken back, and then the watcher tells about the saved file before anything else does. The row must not get
    /// the words that were taken back: later the version of the file is the same, so nobody would look at it again.
    @Test func newDatesNeverBringBackWhatWasTakenBack() async throws {
        let url = try self.notes.write("a.org", Self.note)
        let (library, indexer) = try self.make()
        await library.scan()
        let view = try await library.openView(on: url)
        let edit = { (text: String) in
            let end = library.live.session.documents[url]?.text.utf8Count ?? 0
            _ = library.replace(end ..< end, with: text, in: url)
        }
        edit("gespeichert\n")
        let save = Task { await library.save(url) }
        await Task.yield()
        edit("verworfen")
        _ = await save.value
        library.indexEdits()
        let end = try #require(library.live.session.documents[url]?.text.utf8Count)
        _ = library.replace(end - 9 ..< end, with: "", in: url)
        #expect(library.live.isDirty(url) == false)
        await library.handle([FileWatcher.Event(url: url, needsRescan: false)])
        await library.save(url)
        #expect(try await self.isUpToDate(indexer) == true)
        #expect(try await indexer.store.search("verworfen", in: .all).isEmpty == true)
        #expect(try await indexer.store.search("gespeichert", in: .all).count == 1)
        await library.closeView(view)
        await library.shutDown()
        await indexer.shutDown()
    }

    @Test func aNoteWithANULCharacterIsFoundByAllItsWords() async throws {
        try self.notes.write("a.org", "#+TITLE: Null\n\nvorher\u{0}nachher ende\n")
        let (library, indexer) = try self.make()
        await library.start()
        await indexer.flush()
        #expect(try await indexer.store.search("vorher", in: .all).count == 1)
        #expect(try await indexer.store.search("ende", in: .all).count == 1)
        await library.shutDown()
        await indexer.shutDown()
    }

    @Test func anIndexWithAMissingTableIsBuiltAnewWhenItOpens() async throws {
        try self.notes.write("a.org", Self.note)
        _ = try NoteIndexStore(url: self.indexFile)
        try SQLiteConnection(url: self.indexFile).execute("DROP TABLE notes_fts")
        let (library, indexer) = try self.make()
        await library.start()
        await indexer.reconcile()
        #expect(try await self.isUpToDate(indexer) == true)
        await library.shutDown()
        await indexer.shutDown()
    }

    @Test func anIndexThatBreaksWhileItIsUsedIsRebuiltOnce() async throws {
        let url = try self.notes.write("a.org", Self.note)
        try self.notes.write("b.org", "Zweite\n")
        let (library, indexer) = try self.make()
        await library.start()
        await indexer.flush()
        let other = try SQLiteConnection(url: self.indexFile)
        try other.execute("DROP TABLE note_contexts")
        try self.notes.write("a.org", Self.note + "- [ ] Brot\n")
        await library.handle([FileWatcher.Event(url: url, needsRescan: false)])
        #expect(try await self.isUpToDate(indexer) == true)
        // The second time the note waits, and other notes are stored on.
        try SQLiteConnection(url: self.indexFile).execute("ALTER TABLE note_contexts RENAME TO gone")
        let third = try self.notes.write("c.org", "#+FILETAGS: :@Büro:\nDritte\n")
        await library.handle([FileWatcher.Event(url: third, needsRescan: false)])
        await indexer.flush()
        #expect(try await indexer.store.paths() == ["a.org", "b.org"])
        try SQLiteConnection(url: self.indexFile).execute("ALTER TABLE gone RENAME TO note_contexts")
        let fourth = try self.notes.write("d.org", "Vierte\n")
        await library.handle([FileWatcher.Event(url: fourth, needsRescan: false)])
        #expect(try await self.isUpToDate(indexer) == true)
        await library.shutDown()
        await indexer.shutDown()
    }

    func setModified(_ seconds: Int, of path: String) throws {
        let date = Date(timeIntervalSince1970: TimeInterval(seconds))
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: self.notes.url(path).path(percentEncoded: false))
    }

    /// The same text with other dates, however it gets them, sorts as a rebuilt index would.
    @Test func newDatesOfAFileReachTheIndex() async throws {
        let first = try self.notes.write("a.org", Self.note)
        try self.notes.write("b.org", "Zweite\n")
        let (library, indexer) = try self.make()
        var changes = 0
        indexer.onChange = { changes += 1 }
        await library.scan()
        let order = {
            await indexer.flush()
            return try await indexer.store.notes(in: .all).map(\.path)
        }
        try self.setModified(10_000, of: "a.org")
        await library.scan()
        #expect(try await order() == ["b.org", "a.org"])
        #expect(try await self.isUpToDate(indexer) == true)
        try self.setModified(2_000_000_000, of: "a.org")
        await library.handle([FileWatcher.Event(url: first, needsRescan: false)])
        #expect(try await order() == ["a.org", "b.org"])
        #expect(try await indexer.store.sidebar(matching: "").notes[.all]?.map(\.path) == ["a.org", "b.org"])
        // Another file with the same bytes.
        try self.notes.remove("a.org")
        try self.notes.write("a.org", Self.note)
        try self.setModified(20_000, of: "a.org")
        await library.scan()
        #expect(try await order() == ["b.org", "a.org"])
        #expect(try await self.isUpToDate(indexer) == true)
        let known = changes
        await library.scan()
        await indexer.flush()
        #expect(changes == known)
        // A new text and new dates right after it, while the row is still being written.
        try self.notes.write("a.org", Self.note + "- [ ] Brot\n")
        async let scan: Void = library.scan()
        try self.setModified(2_100_000_000, of: "a.org")
        await scan
        await library.scan()
        #expect(try await self.isUpToDate(indexer) == true)
        #expect(try await order() == ["a.org", "b.org"])
        await library.shutDown()
        await indexer.shutDown()
    }

    /// Whatever fails is done later without another event: after a lock, which nothing more is tried during, and after any other error.
    @Test(arguments: [IndexFailure.busy, IndexFailure.unreadable])
    func whatFailedIsTriedAgain(error: SQLiteError) async throws {
        try self.notes.write("a.org", Self.note)
        try self.notes.write("gone.org", "Alt\n")
        let failure = IndexFailure()
        let (library, indexer) = try self.make(failure: failure)
        await library.scan()
        await indexer.flush()
        failure.set(error)
        try self.notes.write("a.org", Self.note + "- [ ] Brot\n")
        try self.notes.write("b.org", "Neu\n")
        try self.notes.remove("gone.org")
        await library.scan()
        await indexer.reconcile()
        #expect(try self.contents(of: self.indexFile).contains { $0.hasPrefix("gone.org") } == true)
        var changes = 0
        indexer.onChange = { changes += 1 }
        failure.set(nil)
        #expect(await waitUntil { changes > 0 })
        #expect(try await self.isUpToDate(indexer) == true)
        #expect(try await indexer.store.paths() == ["a.org", "b.org"])
        await library.shutDown()
        await indexer.shutDown()
    }

    /// A row that couldn't be removed is about a note that is there again: the new one stays.
    @Test func aNoteThatIsThereAgainKeepsItsRow() async throws {
        let url = try self.notes.write("a.org", Self.note)
        let failure = IndexFailure()
        let (library, indexer) = try self.make(failure: failure)
        await library.scan()
        await indexer.flush()
        try self.notes.remove("a.org")
        failure.set(IndexFailure.unreadable, times: 1)
        await library.handle([FileWatcher.Event(url: url, needsRescan: false)])
        await indexer.flush()
        try self.notes.write("a.org", "#+TITLE: Wieder da\n")
        await library.handle([FileWatcher.Event(url: url, needsRescan: false)])
        await indexer.flush()
        try await Task.sleep(for: .milliseconds(100))
        #expect(try await indexer.store.notes(in: .all).map(\.title) == ["Wieder da"])
        #expect(try await self.isUpToDate(indexer) == true)
        // Also when the removal comes after the note is back already.
        indexer.handle(.removed(url))
        #expect(try await self.isUpToDate(indexer) == true)
        await library.shutDown()
        await indexer.shutDown()
    }

    /// Reading finds the damage here, not a note that is stored.
    @Test func damageThatAReaderFindsIsRepairedOnce() async throws {
        try self.notes.write("a.org", Self.note)
        try self.notes.write("b.org", "Zweite\n")
        let failure = IndexFailure()
        let (library, indexer) = try self.make(failure: failure)
        await library.scan()
        await indexer.flush()
        var changes = 0
        indexer.onChange = { changes += 1 }
        // Nothing but damage is a reason to start over.
        failure.set(IndexFailure.unreadable, times: 1)
        _ = try? await indexer.store.counts()
        await indexer.flush()
        #expect(changes == 0)
        try SQLiteConnection(url: self.indexFile).execute("DROP TABLE note_tags")
        await #expect(throws: SQLiteError.self) {
            _ = try await indexer.store.counts()
        }
        #expect(await waitUntil { changes == 1 })
        #expect(try await self.isUpToDate(indexer) == true)
        #expect(try await indexer.store.counts().all == 2)
        // The second time it stays as it is.
        failure.set(IndexFailure.corrupt)
        _ = try? await indexer.store.counts()
        await indexer.flush()
        #expect(await indexer.store.isDamaged == true)
        #expect(changes == 1)
        await library.shutDown()
        await indexer.shutDown()
    }

    /// The index can't even be made anew at first.
    @Test func aRebuildThatFailsIsTriedAgain() async throws {
        try self.notes.write("a.org", Self.note)
        let (library, indexer) = try self.make()
        await library.scan()
        await indexer.flush()
        try SQLiteConnection(url: self.indexFile).execute("DROP TABLE note_tags")
        let folder = self.recovery.url.path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        _ = try? await indexer.store.counts()
        await indexer.flush()
        await #expect(throws: SQLiteError.unavailable) {
            _ = try await indexer.store.counts()
        }
        var changes = 0
        indexer.onChange = { changes += 1 }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder)
        #expect(await waitUntil { changes > 0 })
        #expect(try await self.isUpToDate(indexer) == true)
        await library.shutDown()
        await indexer.shutDown()
    }

    @Test func reconcilingWithoutTheLibraryDoesNothing() async throws {
        var library: NotesLibrary? = NotesLibrary(folder: self.notes.url, configuration: .testing(recovery: self.recovery.url))
        let store = try NoteIndexStore(url: self.indexFile)
        let indexer = NoteIndexer(library: try #require(library), store: store)
        try await store.upsert(NoteRecord.testing(path: "kept.org"))
        library = nil
        await indexer.reconcile()
        #expect(try await store.paths() == ["kept.org"])
        await indexer.shutDown()
    }
}
