import Foundation
import Testing

@testable import Internote

/// Structured queries on an index with notes `a` to `f`.
struct QueryStoreTests {
    let folder: TemporaryFolder

    init() throws {
        self.folder = try TemporaryFolder()
    }

    func store() throws -> NoteIndexStore {
        return try NoteIndexStore(url: self.folder.url.appending(path: "index.sqlite"))
    }

    static let records = [
        NoteRecord.testing(path: "a", title: "Einkauf", contexts: ["Zuhause"], modified: 600, tags: ["shopping", "Käse"], body: "Hafermilch und oat milk\nBrot"),
        NoteRecord.testing(path: "b", title: "Milk", contexts: ["Zuhause"], modified: 500, tags: ["shopping"], body: "milk, bread, butter"),
        NoteRecord.testing(path: "c", title: "Arbeit", contexts: ["Büro", "zu_Hause"], modified: 400, tags: ["work"], body: "Milkshake in der Pause"),
        NoteRecord.testing(path: "d", title: "Idee", modified: 300, tags: ["KÄSE"], body: "Ein Gedanke AND noch einer"),
        NoteRecord.testing(path: "e", title: "Weg", contexts: ["Zuhause"], modified: 200, tags: ["shopping"], isTrashed: true, body: "milk"),
        NoteRecord.testing(path: "f", title: "Leer", modified: 100)
    ]

    func paths(_ text: String) async throws -> [String] {
        let store = try self.store()
        for record in Self.records {
            try await store.upsert(record)
        }
        return try await store.notes(matching: try #require(try Query(text))).map(\.path)
    }

    @Test(arguments: [
        ("@Zuhause", ["a", "b"]), ("@zuhause #SHOPPING", ["a", "b"]), ("#käse", ["a", "d"]), ("@zu-hause", ["c"]), ("milk", ["a", "b", "c"]), ("\"oat milk\"", ["a"]),
        ("\"milk oat\"", []), ("\"mil\"", []), ("mil", ["a", "b", "c"]), ("milk AND bread", ["b"]), ("bread OR Gedanke", ["b", "d"]), ("NOT milk", ["d", "f"]),
        ("NOT @Zuhause", ["c", "d", "f"]), ("@Zuhause NOT \"oat milk\"", ["b"]), ("@Zuhause AND (#work OR bread)", ["b"]), ("#work OR #shopping", ["a", "b", "c"]),
        ("NOT (milk OR #käse)", ["f"]), ("\"AND\"", ["d"]), ("kase", ["a", "d"]), ("shopping", ["a", "b"]), ("@Nirgends", []), ("NOT NOT bread", ["b"])
    ])
    func everyOperatorSelectsItsNotes(text: String, expected: [String]) async throws {
        #expect(try await self.paths(text).sorted() == expected)
    }

    @Test func theBestMatchComesFirstAndNotesWithoutTheWordsLast() async throws {
        #expect(try await self.paths("milk").first == "b")
        // `d` only has the tag.
        #expect(try await self.paths("bread OR #käse") == ["b", "a", "d"])
        #expect(try await self.paths("NOT milk") == ["d", "f"])
    }

    @Test func resultsHaveTheirDetails() async throws {
        let store = try self.store()
        for record in Self.records {
            try await store.upsert(record)
        }
        let note = try #require(try await store.notes(matching: .and([.phrase("oat milk"), .context("Zuhause")])).first)
        #expect(note.contexts == ["Zuhause"])
        #expect(Set(note.tags) == ["shopping", "Käse"])
        #expect(note.excerpt.contains("\(NoteSummary.matchStart)oat milk\(NoteSummary.matchEnd)") == true)
        #expect(try await store.notes(matching: .context("Zuhause")).map(\.excerpt) == ["Hafermilch und oat milk", "milk, bread, butter"])
        #expect(try await store.notes(matching: .or([.word("nirgends"), .tag("work")])).map(\.excerpt) == ["Milkshake in der Pause"])
    }

    /// One word at a time, a query and the search in the sidebar find the same notes.
    @Test(arguments: ["milk", "kase", "Gedank", "und", "o", "xyz"])
    func aWordFindsWhatTheSidebarFinds(word: String) async throws {
        let store = try self.store()
        for record in Self.records {
            try await store.upsert(record)
        }
        #expect(try await store.notes(matching: .word(word)) == store.search(word, in: .all))
    }

    /// The snippets as a statement with the row numbers written into it finds them.
    func excerpts(of rows: [String], for relevance: String) throws -> [String: String] {
        let connection = try SQLiteConnection(url: self.folder.url.appending(path: "index.sqlite"))
        let names = rows.map { "'\($0)'" }.joined(separator: ",")
        let found = try connection.query(
            "SELECT path, snippet(notes_fts, 2, char(2), char(3), '…', 12) FROM notes_fts WHERE notes_fts MATCH ? AND +rowid IN (SELECT rowid FROM notes WHERE path IN (\(names)))",
            [.text(relevance)]
        ) { ($0.text(0), $0.text(1)) }
        return Dictionary(uniqueKeysWithValues: found)
    }

    /// Every result needs the excerpts of other notes, and still no statement of its own.
    @Test func aThousandResultsNeedTheSameStatements() async throws {
        let store = try self.store()
        for number in 0 ..< 1_000 {
            try await store.upsert(NoteRecord.testing(path: "n\(number)", modified: number, tags: ["t\(number)a"], body: "Zeile\nmilk bread \(number)"))
        }
        for limit in [0, 1, NoteIndexStore.searchLimit, nil] {
            let notes = try await store.notes(matching: .word("milk"), limit: limit)
            #expect(notes.count == limit ?? 1_000)
            let expected = try self.excerpts(of: notes.map(\.path), for: "\"milk\"*")
            #expect(notes.allSatisfy { expected[$0.path] == $0.excerpt && $0.excerpt.contains(NoteSummary.matchStart) } == true)
        }
        let query = { (number: Int) in Query.and([.tag("t\(number)a"), .word("milk")]) }
        #expect(try await store.notes(matching: query(0)).map(\.path) == ["n0"])
        let statements = try await store.usage().statements
        for number in 0 ..< 1_000 {
            #expect(try await store.notes(matching: query(number)).map(\.path) == ["n\(number)"])
        }
        #expect(try await store.usage().statements == statements)
    }

    @Test(arguments: ["milk\"", "a*b", "NEAR(milk bread)", "title:Milk", "x'; DROP TABLE notes; --", "^milk", "{a b}", "ä̈ö"])
    func textIsOnlyText(text: String) async throws {
        let store = try self.store()
        try await store.upsert(Self.records[1])
        _ = try await store.notes(matching: .and([.word(text), .phrase(text), .context(text), .tag(text)]))
        #expect(try await store.paths() == ["b"])
    }

    @Test func aLongQueryIsNoProblem() async throws {
        let store = try self.store()
        try await store.upsert(Self.records[1])
        let words = Array(repeating: "milk", count: 3_000)
        #expect(try await store.notes(matching: try #require(try Query(words.joined(separator: " ")))).count == 1)
        #expect(try await store.notes(matching: try #require(try Query(words.joined(separator: " OR NOT ")))).count == 1)
        #expect(try await store.notes(matching: try #require(try Query(String(repeating: "(NOT ", count: 49) + "milk" + String(repeating: ")", count: 49)))).isEmpty == true)
    }

    @Test func aQueryOverFiveThousandNotesIsFast() async throws {
        let store = try self.store()
        let words = ["milk", "bread", "butter", "cheese", "apple", "paper", "meeting", "garden", "music", "travel"]
        for index in 0 ..< 5_000 {
            let body = (0 ..< 60).map { place -> String in
                let word = words[(index * 7 + place * place) % words.count]
                return "\(word)\((place + index) % 13)"
            }.joined(separator: " ")
            try await store.upsert(
                NoteRecord.testing(
                    path: "\(index)", title: "\(words[index % 10]) \(index)", contexts: [index % 3 == 0 ? "Home" : "Work"], modified: index, tags: [words[index % 7]], body: body))
        }
        // The last two search the most, so their limits only catch what takes half a second or more, such as going through the whole ranking
        // for each note, also on a slow CI runner.
        let limits: [(String, Duration)] = [
            ("milk", .milliseconds(50)), ("@Home #bread", .milliseconds(50)), ("@Home AND (#milk OR cheese) NOT \"apple1 paper2\"", .milliseconds(50)),
            ("NOT milk1", .milliseconds(50)), ("milk bread butter cheese", .milliseconds(200)), ("m OR b OR c", .milliseconds(200))
        ]
        for (text, limit) in limits {
            let query = try #require(try Query(text))
            var durations: [Duration] = []
            for _ in 0 ..< 5 {
                let start = ContinuousClock.now
                _ = try await store.notes(matching: query)
                durations.append(ContinuousClock.now - start)
            }
            let fastest = try #require(durations.min())
            #expect(fastest < limit, "\(text)")
        }
    }
}
