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

    func make() throws -> (NotesLibrary, NoteIndexer) {
        let library = NotesLibrary(folder: self.notes.url, configuration: .testing(recovery: self.recovery.url))
        let store = try NoteIndexStore(url: self.recovery.url.appending(path: "index.sqlite"))
        let indexer = NoteIndexer(library: library, store: store)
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
        #expect(changes >= 3)
        await library.shutDown()
        await indexer.shutDown()
    }

    /// Everything the index holds about the notes, in a stable order.
    func dump(_ store: NoteIndexStore) async throws -> [String] {
        let notes = try await store.notes(in: .all).map { "\($0)" }.sorted()
        let todos = try await store.openTodos().map { "\($0)" }.sorted()
        let counts = "\(try await store.counts())"
        let search = try await store.search("milch", in: .all).map(\.path)
        return notes + todos + [counts] + search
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
        #expect(try await indexer.store.openTodos().count == 2)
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
        await indexer.reconcile()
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

    @Test func reconcilingWithoutTheLibraryDoesNothing() async throws {
        var library: NotesLibrary? = NotesLibrary(folder: self.notes.url, configuration: .testing(recovery: self.recovery.url))
        let store = try NoteIndexStore(url: self.recovery.url.appending(path: "index.sqlite"))
        let indexer = NoteIndexer(library: try #require(library), store: store)
        try await store.upsert(NoteRecord.testing(path: "kept.org"))
        library = nil
        await indexer.reconcile()
        #expect(try await store.paths() == ["kept.org"])
        await indexer.shutDown()
    }
}
