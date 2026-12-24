import Foundation
import Testing

@testable import Internote

struct NoteIndexStoreTests {
    let folder: TemporaryFolder
    let url: URL

    init() throws {
        self.folder = try TemporaryFolder()
        self.url = self.folder.url.appending(path: "Index/index.sqlite")
    }

    static let shopping = NoteRecord.testing(
        path: "20261220T152700-wochenendeinkauf.org", title: "Wochenendeinkauf", contexts: ["Haushalt"], modified: 300, tags: ["einkauf", "Wochenende"],
        todos: [NoteTodo(offset: 10, text: "Milch", state: .open), NoteTodo(offset: 20, text: "Brot", state: .done)],
        body: "Milch\nBrot\nKartoffeln, 2 kg")
    static let meeting = NoteRecord.testing(
        path: "meeting.org", title: "Meeting mit Müller", contexts: ["Arbeit"], modified: 200, tags: ["work"],
        todos: [NoteTodo(offset: 5, text: "Agenda", state: .partial)], body: "Brot holen danach")
    static let idea = NoteRecord.testing(path: "sub/idea.org", title: "Idee", modified: 100, body: "Eine Idee über Brot")

    func filled() async throws -> NoteIndexStore {
        let store = try NoteIndexStore(url: self.url)
        for record in [Self.shopping, Self.meeting, Self.idea] {
            try await store.upsert(record)
        }
        return store
    }

    @Test func notesListNewestFirstWithTheirDetails() async throws {
        let notes = try await self.filled().notes(in: .all)
        #expect(notes.map(\.path) == [Self.shopping.path, Self.meeting.path, Self.idea.path])
        let first = try #require(notes.first)
        #expect(first.title == "Wochenendeinkauf")
        #expect(first.tags == ["einkauf", "Wochenende"])
        #expect(first.modified == Date(timeIntervalSince1970: 300))
        #expect(first.openTodos == 1)
        #expect(first.doneTodos == 1)
        #expect(first.excerpt == "Milch")
        #expect(notes[2].tags.isEmpty == true)
    }

    @Test(arguments: [
        (NoteFilter.inbox, ["sub/idea.org"]), (.context("Arbeit"), ["meeting.org"]), (.tag("WOCHENENDE"), ["20261220T152700-wochenendeinkauf.org"]),
        (.openTodos, ["20261220T152700-wochenendeinkauf.org", "meeting.org"]), (.context("Nowhere"), [])
    ])
    func filtersSelectTheirNotes(filter: NoteFilter, paths: [String]) async throws {
        #expect(try await self.filled().notes(in: filter).map(\.path) == paths)
    }

    @Test func deletedNotesAreInTheTrashOnly() async throws {
        let store = try await self.filled()
        let old = NoteRecord.testing(
            path: "old.org", title: "Alt", contexts: ["Arbeit"], modified: 400, tags: ["work", "alt"], todos: [NoteTodo(offset: 1, text: "x", state: .open)],
            isTrashed: true, body: "Brot")
        try await store.upsert(old)
        #expect(try await store.notes(in: .trash).map(\.path) == ["old.org"])
        for filter in [NoteFilter.all, .inbox, .openTodos, .context("arbeit"), .tag("work"), .tag("alt")] {
            #expect(try await store.notes(in: filter).contains { $0.path == "old.org" } == false)
        }
        #expect(try await store.search("Brot", in: .all).contains { $0.path == "old.org" } == false)
        #expect(try await store.search("Brot", in: .trash).map(\.path) == ["old.org"])
        #expect(try await store.openTodos().contains { $0.path == "old.org" } == false)
        let counts = try await store.counts()
        #expect(counts.all == 3)
        #expect(counts.openTodos == 2)
        #expect(counts.contexts == [NameCount(name: "Arbeit", count: 1), NameCount(name: "Haushalt", count: 1), NameCount(name: "Trash", count: 1)])
        #expect(counts.tags.map(\.name).contains("alt") == false)
        // The Trash comes last, whatever the alphabet says.
        try await store.upsert(NoteRecord.testing(path: "zoo.org", title: "Zoo", contexts: ["Zoo"], modified: 500))
        #expect(try await store.counts().contexts.map(\.name) == ["Arbeit", "Haushalt", "Zoo", "Trash"])
    }

    @Test func unchangedNotesAreSkippedAndChangedOnesReplaced() async throws {
        let store = try await self.filled()
        #expect(try await store.upsert(Self.shopping) == false)
        let changed = NoteRecord.testing(path: Self.shopping.path, title: "Einkauf", modified: 400, diskVersion: "v2", tags: ["neu"], body: "Äpfel")
        #expect(try await store.upsert(changed) == true)
        let notes = try await store.notes(in: .all)
        #expect(notes.count == 3)
        #expect(notes.first?.title == "Einkauf")
        #expect(notes.first?.tags == ["neu"])
        #expect(notes.first?.openTodos == 0)
        #expect(try await store.search("milch", in: .all).isEmpty == true)
        #expect(try await store.search("apfel", in: .all).map(\.path) == [Self.shopping.path])
        #expect(try await store.counts().tags.map(\.name) == ["neu", "work"])
    }

    @Test func removedNotesLeaveEverything() async throws {
        let store = try await self.filled()
        try await store.remove(path: Self.shopping.path)
        try await store.remove(path: "never-there.org")
        #expect(try await store.paths() == [Self.meeting.path, Self.idea.path])
        #expect(try await store.search("kartof", in: .all).isEmpty == true)
        #expect(try await store.openTodos().map(\.path) == [Self.meeting.path])
    }

    @Test func searchFindsPrefixesWithoutDiacritics() async throws {
        let store = try await self.filled()
        #expect(try await store.search("kartof", in: .all).map(\.path) == [Self.shopping.path])
        #expect(try await store.search("Muller", in: .all).map(\.path) == [Self.meeting.path])
        #expect(try await store.search("einkauf", in: .all).map(\.path) == [Self.shopping.path])
        #expect(try await store.search("milch brot", in: .all).map(\.path) == [Self.shopping.path])
        #expect(try await store.search("say \"hi\" OR", in: .all).isEmpty == true)
    }

    @Test func titleMatchesRankAboveBodyMatches() async throws {
        let store = try await self.filled()
        try await store.upsert(NoteRecord.testing(path: "brot.org", title: "Brot backen", modified: 50, body: "Mehl und Wasser"))
        #expect(try await store.search("brot", in: .all).first?.path == "brot.org")
    }

    @Test func searchMarksTheMatchAndRespectsTheFilter() async throws {
        let store = try await self.filled()
        let results = try await store.search("brot", in: .context("Arbeit"))
        #expect(results.map(\.path) == [Self.meeting.path])
        #expect(results.first?.excerpt == "\(NoteSummary.matchStart)Brot\(NoteSummary.matchEnd) holen danach")
        #expect(try await store.search("  ", in: .inbox).map(\.path) == [Self.idea.path])
    }

    @Test func countsFeedTheSidebar() async throws {
        let counts = try await self.filled().counts()
        #expect(counts.all == 3)
        #expect(counts.inbox == 1)
        #expect(counts.openTodos == 2)
        #expect(counts.contexts == [NameCount(name: "Arbeit", count: 1), NameCount(name: "Haushalt", count: 1)])
        #expect(counts.tags == [NameCount(name: "einkauf", count: 1), NameCount(name: "Wochenende", count: 1), NameCount(name: "work", count: 1)])
        #expect(try await NoteIndexStore(url: self.folder.url.appending(path: "empty.sqlite")).counts() == SidebarCounts())
    }

    @Test func aNoteCanBeInSeveralContexts() async throws {
        let store = try await self.filled()
        try await store.upsert(NoteRecord.testing(path: "both.org", contexts: ["Arbeit", "Haushalt"], modified: 50))
        #expect(try await store.notes(in: .context("arbeit")).map(\.path) == ["meeting.org", "both.org"])
        #expect(try await store.notes(in: .context("haushalt")).map(\.path) == [Self.shopping.path, "both.org"])
        #expect(try await store.counts().contexts.map(\.count) == [2, 2])
        #expect(try await store.counts().inbox == 1)
        // A context found only through the search text, as when just the title names it.
        #expect(try await store.search("haush", in: .all).map(\.path).contains("both.org") == true)
    }

    @Test func caseNeverMattersUmlautsIncluded() async throws {
        let store = try NoteIndexStore(url: self.url)
        try await store.upsert(NoteRecord.testing(path: "a.org", contexts: ["garden-work", "büro"], tags: ["shopping"]))
        try await store.upsert(NoteRecord.testing(path: "b.org", contexts: ["Garden-Work", "BÜRO"], tags: ["Shopping"]))
        let counts = try await store.counts()
        #expect(counts.contexts == [NameCount(name: "BÜRO", count: 2), NameCount(name: "Garden-Work", count: 2)])
        #expect(counts.tags == [NameCount(name: "Shopping", count: 2)])
        #expect(counts.contexts.map(\.key) == ["büro", "garden_work"])
        #expect(try await store.notes(in: .context("Büro")).count == 2)
        #expect(try await store.notes(in: .tag("SHOPPING")).count == 2)
    }

    @Test func openTodosListOpenAndPartialItemsByNote() async throws {
        let todos = try await self.filled().openTodos()
        #expect(todos.map(\.todo.text) == ["Milch", "Agenda"])
        #expect(todos.map(\.todo.state) == [.open, .partial])
        #expect(todos.first?.noteTitle == "Wochenendeinkauf")
        #expect(try await self.filled().openTodos(in: .context("Arbeit")).map(\.path) == [Self.meeting.path])
    }

    @Test func deletingTheDatabaseLosesNothingButTheRows() async throws {
        _ = try await self.filled()
        let reopened = try NoteIndexStore(url: self.url)
        #expect(try await reopened.paths().count == 3)
        let discarded = try NoteIndexStore(url: self.url, discardingExisting: true)
        #expect(try await discarded.paths().isEmpty == true)
    }

    @Test func anotherSchemaVersionIsRebuilt() async throws {
        _ = try await self.filled()
        try SQLiteConnection(url: self.url).setUserVersion(1)
        let store = try NoteIndexStore(url: self.url)
        #expect(try await store.paths().isEmpty == true)
        try await store.upsert(Self.idea)
        #expect(try await store.paths() == [Self.idea.path])
    }

    @Test func unreadableFileIsRebuilt() async throws {
        try FileManager.default.createDirectory(at: self.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not a database".utf8).write(to: self.url)
        let store = try NoteIndexStore(url: self.url)
        #expect(try await store.paths().isEmpty == true)
    }

    @Test func indexThatCannotBeCreatedThrows() throws {
        let blocker = self.folder.url.appending(path: "file")
        try Data().write(to: blocker)
        #expect(throws: (any Error).self) {
            _ = try NoteIndexStore(url: blocker.appending(path: "index.sqlite"))
        }
    }

    @Test func closedStoreRejectsCalls() async throws {
        let store = try await self.filled()
        await store.close()
        await #expect(throws: SQLiteError.closed) {
            _ = try await store.notes(in: .all)
        }
    }

    @Test func listQueriesOverAThousandNotesTakeUnderFiftyMilliseconds() async throws {
        let store = try NoteIndexStore(url: self.url)
        for number in 0 ..< 1_000 {
            let record = NoteRecord.testing(
                path: "note-\(number).org", contexts: number.isMultiple(of: 3) ? ["Arbeit"] : [], modified: number, tags: ["tag\(number % 10)"],
                todos: [NoteTodo(offset: 1, text: "Punkt", state: number.isMultiple(of: 2) ? .open : .done)], body: "Text \(number)\nmore")
            try await store.upsert(record)
        }
        for filter in [NoteFilter.all, .inbox, .context("Arbeit"), .tag("TAG3"), .openTodos] {
            let clock = ContinuousClock()
            var count = 0
            let duration = try await clock.measure {
                count = try await store.notes(in: filter).count
            }
            #expect(count > 0)
            #expect(duration < .milliseconds(50))
        }
    }
}
