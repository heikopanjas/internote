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
        body: "Milch\nBrot\nKartoffeln, 2 kg")
    static let meeting = NoteRecord.testing(
        path: "meeting.org", title: "Meeting mit Müller", contexts: ["Arbeit"], modified: 200, tags: ["work"], body: "Brot holen danach")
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
        #expect(first.excerpt == "Milch")
        #expect(notes[2].tags.isEmpty == true)
    }

    @Test(arguments: [
        (NoteFilter.inbox, ["sub/idea.org"]), (.context("Arbeit"), ["meeting.org"]), (.tag("WOCHENENDE"), ["20261220T152700-wochenendeinkauf.org"]),
        (.context("Nowhere"), [])
    ])
    func filtersSelectTheirNotes(filter: NoteFilter, paths: [String]) async throws {
        #expect(try await self.filled().notes(in: filter).map(\.path) == paths)
    }

    @Test func deletedNotesAreInTheTrashOnly() async throws {
        let store = try await self.filled()
        let old = NoteRecord.testing(
            path: "old.org", title: "Alt", contexts: ["Arbeit"], modified: 400, tags: ["work", "alt"],
            isTrashed: true, body: "Brot")
        try await store.upsert(old)
        #expect(try await store.notes(in: .trash).map(\.path) == ["old.org"])
        for filter in [NoteFilter.all, .inbox, .context("arbeit"), .tag("work"), .tag("alt")] {
            #expect(try await store.notes(in: filter).contains { $0.path == "old.org" } == false)
        }
        #expect(try await store.search("Brot", in: .all).contains { $0.path == "old.org" } == false)
        #expect(try await store.search("Brot", in: .trash).map(\.path) == ["old.org"])
        let counts = try await store.counts()
        #expect(counts.all == 3)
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
        #expect(try await store.search("milch", in: .all).isEmpty == true)
        #expect(try await store.search("apfel", in: .all).map(\.path) == [Self.shopping.path])
        #expect(try await store.counts().tags.map(\.name) == ["neu", "work"])
    }

    /// A restored backup or a sync can change the dates alone, in both directions. The words aren't stored again for that.
    @Test func newDatesOfTheSameTextAreStoredAlone() async throws {
        let store = try await self.filled()
        let dated = { (modified: Int, version: String) in
            NoteRecord.testing(
                path: Self.idea.path, title: Self.idea.title, modified: modified, diskVersion: version, body: "andere Worte")
        }
        #expect(try await store.upsert(dated(900, "v1")) == true)
        #expect(try await store.notes(in: .all).map(\.path) == [Self.idea.path, Self.shopping.path, Self.meeting.path])
        #expect(try await store.search("worte", in: .all).isEmpty == true)
        #expect(try await store.search("idee", in: .all).count == 1)
        let runs = try await store.usage().runs
        #expect(try await store.upsert(dated(900, "v1")) == false)
        #expect(try await store.usage().runs == runs + 1)
        #expect(try await store.upsert(dated(1, "v1")) == true)
        #expect(try await store.notes(in: .all).map(\.path) == [Self.shopping.path, Self.meeting.path, Self.idea.path])
    }

    @Test func removedNotesLeaveEverything() async throws {
        let store = try await self.filled()
        try await store.remove(path: Self.shopping.path)
        try await store.remove(path: "never-there.org")
        #expect(try await store.paths() == [Self.meeting.path, Self.idea.path])
        #expect(try await store.search("kartof", in: .all).isEmpty == true)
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

    /// The number of the file, which another file at the same path doesn't have.
    func fileNumber() throws -> UInt64? {
        return try FileManager.default.attributesOfItem(atPath: self.url.path(percentEncoded: false))[.systemFileNumber] as? UInt64
    }

    /// A lock passes, so it is no reason to throw the index away, neither a good one nor one of another version.
    @Test(arguments: [NoteIndexSchema.version, 1])
    func aLockedIndexIsLeftAlone(version: Int64) async throws {
        let store = try await self.filled()
        await store.close()
        var locking: SQLiteConnection? = try SQLiteConnection(url: self.url)
        try locking?.execute("PRAGMA journal_mode = DELETE")
        try locking?.setUserVersion(version)
        try locking?.execute("BEGIN EXCLUSIVE")
        let number = try self.fileNumber()
        #expect(throws: SQLiteError.self) {
            _ = try NoteIndexStore(url: self.url)
        }
        #expect(try self.fileNumber() == number)
        try locking?.execute("COMMIT")
        locking = nil
        let reopened = try NoteIndexStore(url: self.url)
        #expect(try await reopened.paths().count == (version == 1 ? 0 : 3))
    }

    @Test func anIndexThatMayNotBeReadIsLeftAlone() async throws {
        let store = try await self.filled()
        await store.close()
        let path = self.url.path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: path)
        #expect(throws: SQLiteError.self) {
            _ = try NoteIndexStore(url: self.url)
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: path)
        #expect(try await NoteIndexStore(url: self.url).paths().count == 3)
    }

    /// Only files of the index are deleted. With anything else at one of its places all stay, and so does what is in it.
    @Test(arguments: ["", "-wal", "-shm"])
    func aFolderInThePlaceOfAFileStays(suffix: String) throws {
        let folder = URL(filePath: self.url.path(percentEncoded: false) + suffix, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let sentinel = folder.appending(path: "wichtig.org")
        try Data("x".utf8).write(to: sentinel)
        if suffix.isEmpty == false {
            try Data("not a database".utf8).write(to: self.url)
        }
        #expect(throws: (any Error).self) {
            _ = try NoteIndexStore(url: self.url, discardingExisting: true)
        }
        #expect(try Data(contentsOf: sentinel) == Data("x".utf8))
        if suffix.isEmpty == false {
            #expect(try Data(contentsOf: self.url) == Data("not a database".utf8))
        }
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

    /// The sidebar gets everything from one list; each entry has to show what a query of its own finds, in the same order.
    @Test(arguments: ["", "brot", "b", "nichts"])
    func theSidebarHasWhatEachFilterFinds(text: String) async throws {
        let store = try await self.filled()
        for number in 0 ..< 500 {
            try await store.upsert(
                NoteRecord.testing(
                    path: "n\(number).org", contexts: number.isMultiple(of: 3) ? [] : ["Arbeit", "Ort \(number % 5)"], modified: number / 7, tags: ["t\(number % 11)", "Work"],
                    isTrashed: number.isMultiple(of: 50), body: number.isMultiple(of: 2) ? "Brot Brot \(number)" : "Butter und Brot"))
        }
        let content = try await store.sidebar(matching: text)
        #expect(content.filters.count > 18)
        #expect(Set(content.notes.keys) == Set(content.filters))
        for filter in content.filters {
            #expect(try await store.search(text, in: filter).map(\.path) == content.notes[filter]?.map(\.path), "\(filter)")
        }
        #expect(content.isSearching == (text.isEmpty == false))
        #expect(content.notes[.all]?.count == (text == "" ? 493 : text == "nichts" ? 0 : NoteIndexStore.searchLimit))
    }

    /// However many entries there are, and without going on for somebody who left.
    @Test func theSidebarNeedsFewStatements() async throws {
        let store = try await self.filled()
        for number in 0 ..< 300 {
            try await store.upsert(NoteRecord.testing(path: "n\(number).org", tags: ["t\(number)a"], body: "Brot"))
        }
        for text in ["", "brot"] {
            let runs = try await store.usage().runs
            #expect(try await store.sidebar(matching: text).filters.count > 300)
            #expect(try await store.usage().runs <= runs + 5)
        }
        let runs = try await store.usage().runs
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await store.sidebar(matching: "brot")
        }
        await #expect(throws: CancellationError.self) {
            _ = try await task.value
        }
        #expect(try await store.usage().runs == runs)
    }

    /// Only what is wrong with the file itself is damage. A statement can fail for a reason of its own.
    @Test(arguments: [(IndexFailure.busy, false), (IndexFailure.unreadable, false), (IndexFailure.corrupt, true), (SQLiteError(code: 1, message: "syntax"), false)])
    func damageIsToldOnce(error: SQLiteError, isDamage: Bool) async throws {
        let failure = IndexFailure()
        let store = try NoteIndexStore(url: self.url, willUse: failure.check)
        let calls = IndexFailure()
        await store.setDamageHandler {
            try? calls.check()
        }
        failure.set(error)
        for _ in 0 ..< 3 {
            await #expect(throws: error) {
                _ = try await store.counts()
            }
        }
        #expect(await store.isDamaged == isDamage)
        #expect(calls.uses == (isDamage == true ? 1 : 0))
        failure.set(nil)
        try await store.rebuild()
        #expect(await store.isDamaged == false)
    }

    @Test func aStoreThatCantBeMadeAnewSaysSo() async throws {
        let store = try await self.filled()
        try SQLiteConnection(url: self.url).execute("DROP TABLE note_tags")
        await #expect(throws: SQLiteError.self) {
            _ = try await store.counts()
        }
        #expect(await store.isDamaged == true)
        let folder = self.url.deletingLastPathComponent().path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        await #expect(throws: (any Error).self) {
            try await store.rebuild()
        }
        await #expect(throws: SQLiteError.unavailable) {
            _ = try await store.counts()
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder)
        try await store.rebuild()
        #expect(try await store.counts() == SidebarCounts())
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
                path: "note-\(number).org", contexts: number.isMultiple(of: 3) ? ["Arbeit"] : [], modified: number, tags: ["tag\(number % 10)"], body: "Text \(number)\nmore")
            try await store.upsert(record)
        }
        for filter in [NoteFilter.all, .inbox, .context("Arbeit"), .tag("TAG3")] {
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
