import Foundation
import Testing

@testable import Internote

@MainActor
struct NoteLinksTests {
    static let source = """
        :PROPERTIES:
        :ID: note-a
        :END:
        #+TITLE: Ä

        * TODO Erste *fette* Zeile [1/3] :tag:
        :PROPERTIES:
        :CUSTOM_ID: eins
        :END:
        ** Zweite
        :PROPERTIES:
        :ID: heading-b
        :END:
        * [#A] Zweite
        #+NAME: daten
        #+BEGIN_SRC sh
        ls
        #+END_SRC
        Ein <<Ziel>> im Text

        """

    let notes: NoteFolder
    let recovery: TemporaryFolder
    let library: NotesLibrary
    let links: NoteLinks
    let first: URL
    let nested: URL

    init() async throws {
        self.notes = try NoteFolder()
        self.recovery = try TemporaryFolder()
        self.library = NotesLibrary(folder: self.notes.url, configuration: .testing(recovery: self.recovery.url))
        self.first = try self.notes.write("a.org", Self.source)
        self.nested = try self.notes.write("sub/b.org", "* Unten\n")
        await self.library.scan()
        let store = try NoteIndexStore(url: self.recovery.url.appending(path: "links.sqlite"), discardingExisting: true)
        let indexer = NoteIndexer(library: self.library, store: store)
        await indexer.reconcile()
        for url in [self.first, self.nested] {
            indexer.handle(.indexed(url))
        }
        await indexer.flush()
        self.links = NoteLinks(library: self.library, store: store)
    }

    /// The line of the target in the source.
    func line(_ destination: String, from note: URL?) async throws -> String {
        guard case .note(let url, let place?) = await self.links.target(of: destination, from: note) else {
            return "nothing"
        }
        let source = try String(contentsOf: url, encoding: .utf8)
        return String(decoding: source.utf8.dropFirst(place).prefix { $0 != UInt8(ascii: "\n") }, as: UTF8.self)
    }

    @Test(arguments: [
        // By its text as org compares it, however the link was written.
        ("*Erste fette Zeile", "* TODO Erste *fette* Zeile [1/3] :tag:"), ("*erste *fette*  ZEILE [2/3]", "* TODO Erste *fette* Zeile [1/3] :tag:"),
        // The first of two.
        ("*Zweite", "** Zweite"), ("#eins", "* TODO Erste *fette* Zeile [1/3] :tag:"), ("daten", "#+BEGIN_SRC sh"), ("ziel", "<<Ziel>> im Text"), ("Zweite", "** Zweite")
    ])
    func partsOfANoteAreFound(part: String, line: String) async throws {
        for destination in ["file:a.org::\(part)", "id:note-a::\(part)"] {
            #expect(try await self.line(destination, from: self.first) == line)
        }
        #expect(try await self.line(part, from: self.first) == line)
        #expect(try await self.line("file:../a.org::\(part)", from: self.nested) == line)
    }

    @Test func headingsHaveIDsOfTheirOwn() async throws {
        #expect(try await self.line("id:heading-b", from: self.nested) == "** Zweite")
        #expect(await self.links.note(withIDIn: "id:heading-b") == self.first)
        #expect(await self.links.note(withIDIn: "id:note-a::*Zweite") == self.first)
        // They work without the index of notes too.
        let links = NoteLinks(library: self.library, store: nil)
        #expect(await links.target(of: "id:heading-b", from: nil) == self.links.target(of: "id:heading-b", from: nil))
    }

    /// Links to notes, and whether they lead back.
    @Test func notesAreNamedByIDOrByFile() async throws {
        #expect(self.library.linkTarget(to: self.first, from: self.nested) == "id:note-a")
        #expect(self.library.linkTarget(to: self.nested, from: self.first) == "file:sub/b.org")
        #expect(self.library.linkTarget(to: self.nested, from: self.nested) == "file:b.org")
        #expect(self.library.linkTarget(to: self.nested, from: nil) == "file:sub/b.org")
        #expect(self.library.linkTarget(to: URL(filePath: "/tmp/x.org"), from: nil) == nil)
        // Two notes with the same ID can't be told apart by it.
        let copy = try self.notes.write("sub/copy.org", ":PROPERTIES:\n:ID: note-a\n:END:\n")
        await self.library.scan()
        let target = try #require(self.library.linkTarget(to: self.first, from: copy))
        #expect(target == "file:../a.org")
        #expect(await self.links.target(of: target, from: copy) == .note(self.first, place: nil))
    }

    /// Also the second of two headings with the same text, in a note that changed since the headings were listed.
    @Test func headingsGetAnID() async throws {
        let url = try self.notes.write("c.org", "* Gleich\na\n* Gleich\nSCHEDULED: <2026-12-29>\nb\n")
        await self.library.scan()
        let headings = self.library.headings(of: url)
        #expect(headings.map(\.title) == ["Gleich", "Gleich"])
        try self.notes.write("c.org", "Neu\n* Gleich\na\n* Gleich\nSCHEDULED: <2026-12-29>\nb\n")
        let id = try await self.library.makeID(for: headings[1], in: url)
        #expect(try self.notes.read("c.org").hasSuffix("* Gleich\na\n* Gleich\nSCHEDULED: <2026-12-29>\n:PROPERTIES:\n:ID: \(id)\n:END:\nb\n") == true)
        #expect(try await self.library.makeID(for: self.library.headings(of: url)[1], in: url) == id)
        await #expect(throws: LibraryError.noteChanged(url)) {
            _ = try await self.library.makeID(for: NoteHeading(title: "Fort", level: 1, place: 0, id: nil, customID: nil), in: url)
        }
        #expect(self.library.headings(of: URL(filePath: "/tmp/x.org")).isEmpty == true)
    }

    /// Before the change is saved.
    @Test func editsCountAtOnce() async throws {
        let view = try await self.library.openView(on: self.nested)
        _ = self.library.replace(0 ..< 0, with: "Neu\n* Oben\n", in: self.nested)
        guard case .note(let url, let place?) = await self.links.target(of: "*Oben", from: self.nested) else {
            Issue.record("The heading isn't found.")
            return
        }
        #expect(url == self.nested)
        let source = try #require(self.library.live.session.documents[self.nested]?.text.string)
        #expect(String(decoding: source.utf8.dropFirst(place), as: UTF8.self).hasPrefix("* Oben") == true)
        await self.library.closeView(view)
    }

    @Test func otherTargetsSayWhatTheyAre() async {
        #expect(await self.links.target(of: "file:sub/b.org", from: self.first) == .note(self.nested, place: nil))
        #expect(await self.links.target(of: "id:note-a", from: nil) == .note(self.first, place: nil))
        #expect(await self.links.target(of: "file:a.org::*Fort", from: nil) == .partMissing(self.first, "Fort"))
        #expect(await self.links.target(of: "file:a.org::#fort", from: nil) == .partMissing(self.first, "fort"))
        #expect(await self.links.target(of: "id:unknown", from: self.first) == .missing)
        #expect(await self.links.target(of: "file:fort.org::*Zweite", from: self.first) == .missing)
        // A link within a note needs one.
        #expect(await self.links.target(of: "*Zweite", from: nil) == .missing)
        #expect(await self.links.target(of: "*Zweite", from: URL(filePath: "/tmp/x.org")) == .partMissing(URL(filePath: "/tmp/x.org"), "Zweite"))
        #expect(await self.links.target(of: "https://orgmode.org/a::b", from: nil) == .external(URL(string: "https://orgmode.org/a::b") ?? self.first))
    }
}
