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
        self.links = NoteLinks(library: self.library)
    }

    /// The line of the target in the source.
    func line(_ destination: String, from note: URL?) throws -> String {
        guard case .note(let url, let place?) = self.links.target(of: destination, from: note) else {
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
            #expect(try self.line(destination, from: self.first) == line)
        }
        #expect(try self.line(part, from: self.first) == line)
        #expect(try self.line("file:../a.org::\(part)", from: self.nested) == line)
    }

    @Test func headingsHaveIDsOfTheirOwn() async throws {
        #expect(try self.line("id:heading-b", from: self.nested) == "** Zweite")
        #expect(self.links.target(of: "id:note-a::*Zweite", from: nil) == self.links.target(of: "file:a.org::*Zweite", from: nil))
    }

    /// The first of several could be the wrong one, for a click as well as for a model.
    @Test func anIDThatSeveralHaveLeadsNowhere() async throws {
        try self.notes.write("copy.org", ":PROPERTIES:\n:ID: note-a\n:END:\n")
        try self.notes.write("same.org", ":PROPERTIES:\n:ID: heading-b\n:END:\n")
        try self.notes.write("case.org", ":PROPERTIES:\n:ID: Fall\n:END:\n* H\n:PROPERTIES:\n:ID: FALL\n:END:\n")
        await self.library.scan()
        for destination in ["id:note-a", "id:note-a::*Zweite", "id:heading-b", "id:NOTE-A", "id:fall"] {
            #expect(self.links.target(of: destination, from: nil) == .ambiguous)
        }
        // An exact one is found among those that only differ in their case.
        #expect(self.links.target(of: "id:Fall", from: nil) == .note(self.notes.url("case.org"), place: nil))
        let heading = try #require(self.library.headings(of: self.first).first { $0.id == "heading-b" })
        await #expect(throws: LibraryError.unusableID) {
            _ = try await self.library.makeID(for: heading, in: self.first)
        }
        #expect(try self.notes.read("a.org") == Self.source)
        #expect(LibraryError.unusableID.reason?.isEmpty == false)
    }

    @Test func theCaseOfAnIDDoesntMatterWhenItIsTheOnlyOne() async throws {
        #expect(self.links.target(of: "id:NOTE-A", from: nil) == .note(self.first, place: nil))
        #expect(self.links.target(of: "id:Heading-B", from: nil) == self.links.target(of: "id:heading-b", from: nil))
        // The one the workspace keeps ready for a note without an ID isn't anywhere yet.
        let key = try #require(self.library.live.fileKey(for: self.nested))
        let provisional = try #require(self.library.live.workspace.files[key]?.document.id)
        #expect(self.links.target(of: "id:\(provisional)", from: nil) == .missing)
    }

    /// What another app wrote just now counts, also when it replaced the note.
    @Test func theFileIsReadAgainBeforeALinkIsFollowed() async throws {
        try self.notes.write("a.org", ":PROPERTIES:\n:ID: anders\n:END:\n")
        #expect(await self.links.currentTarget(of: "id:note-a", from: nil) == .missing)
        #expect(await self.links.currentTarget(of: "file:a.org::*Zweite", from: nil) == .partMissing(self.first, "Zweite"))
        #expect(await self.links.currentTarget(of: "id:anders", from: nil) == .note(self.first, place: nil))
        #expect(await self.links.currentTarget(of: "https://orgmode.org", from: nil) == .external(try #require(URL(string: "https://orgmode.org"))))
        let view = try await self.library.openView(on: self.first)
        _ = self.library.replace(18 ..< 24, with: "neu", in: self.first)
        #expect(self.links.target(of: "id:neu", from: nil) == .note(self.first, place: nil))
        await self.library.closeView(view)
    }

    /// Two colons can belong to an ID, and start a part of a note.
    @Test func idsMayHaveTwoColons() async throws {
        let long = try self.notes.write("long.org", ":PROPERTIES:\n:ID: unique::id\n:END:\n* Kopf\n* Teil\n:PROPERTIES:\n:ID: teil::zwei\n:END:\n")
        let short = try self.notes.write("short.org", ":PROPERTIES:\n:ID: unique\n:END:\n* id\n")
        await self.library.scan()
        #expect(self.links.target(of: "id:unique::id", from: nil) == .note(long, place: nil))
        #expect(try self.line("id:unique::id::*Kopf", from: nil) == "* Kopf")
        #expect(try self.line("id:teil::zwei", from: nil) == "* Teil")
        #expect(try self.line("id:unique::*id", from: nil) == "* id")
        #expect(self.links.target(of: "id:unique", from: nil) == .note(short, place: nil))
        // Emacs would look for a part of the other note, so the file is named.
        let target = try #require(self.library.linkTarget(to: long, from: nil))
        #expect(target == "file:long.org")
        #expect(self.links.target(of: target, from: nil) == .note(long, place: nil))
    }

    /// Links to files with brackets are written so that org finds them, and lead back.
    @Test func anyFileThatOrgCanNameIsNamed() async throws {
        let bracket = try self.notes.write("a [1].org", "Text\n")
        let colons = try self.notes.write("C::D.org", "Text\n")
        await self.library.scan()
        let target = try #require(self.library.linkTarget(to: bracket, from: nil))
        #expect(target == "file:a \\[1\\].org")
        #expect(self.links.target(of: target, from: nil) == .note(bracket, place: nil))
        #expect(LinkEdit.link(to: target, title: "T", at: LinkEdit.Place(range: NSRange(location: 0, length: 0), label: nil)) == "[[file:a \\[1\\].org][T]]")
        #expect(self.library.linkTarget(to: colons, from: nil) == nil)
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
        #expect(self.links.target(of: target, from: copy) == .note(self.first, place: nil))
    }

    /// Also the second of two headings with the same text.
    @Test func headingsGetAnID() async throws {
        let url = try self.notes.write("c.org", "* Gleich\na\n* Gleich\nSCHEDULED: <2026-12-29>\nb\n")
        await self.library.scan()
        let headings = self.library.headings(of: url)
        #expect(headings.map(\.title) == ["Gleich", "Gleich"])
        let id = try await self.library.makeID(for: headings[1], in: url)
        #expect(try self.notes.read("c.org").hasSuffix("* Gleich\na\n* Gleich\nSCHEDULED: <2026-12-29>\n:PROPERTIES:\n:ID: \(id)\n:END:\nb\n") == true)
        // Once it has one, it is found by it, wherever it is.
        let named = self.library.headings(of: url)[1]
        let source = try self.notes.read("c.org")
        try self.notes.write("c.org", source.replacing("* Gleich\na\n", with: "") + "* Gleich\na\n")
        #expect(try await self.library.makeID(for: named, in: url) == id)
        #expect(self.library.headings(of: URL(filePath: "/tmp/x.org")).isEmpty == true)
    }

    /// The other of two equal headings must not get the ID instead, so nothing is changed and the user chooses again.
    @Test(arguments: ["Neu\n* Gleich\na\n* Gleich\nb\n", "* Gleich\nb\n* Gleich\na\n", "* Gleich\na\n", "* Gleich\na\n* Anders\nb\n"])
    func aHeadingIsNeverTakenForAnother(changed: String) async throws {
        let url = try self.notes.write("c.org", "* Gleich\na\n* Gleich\nb\n")
        await self.library.scan()
        let heading = self.library.headings(of: url)[1]
        try self.notes.write("c.org", changed)
        await #expect(throws: LibraryError.noteChanged(url)) {
            _ = try await self.library.makeID(for: heading, in: url)
        }
        #expect(try self.notes.read("c.org") == changed)
    }

    /// A second `:ID:` beside one that is none would only look like a link that works.
    @Test(arguments: [":ID: bad id\n", ":ID:\n", ":ID: a\n:ID: b\n"])
    func aHeadingWithAnUnusableIDGetsNoOther(lines: String) async throws {
        let source = "* Kopf\n:PROPERTIES:\n\(lines):END:\n"
        let url = try self.notes.write("c.org", source)
        await self.library.scan()
        await #expect(throws: LibraryError.unusableID) {
            _ = try await self.library.makeID(for: self.library.headings(of: url)[0], in: url)
        }
        #expect(try self.notes.read("c.org") == source)
    }

    /// Before the change is saved.
    @Test func editsCountAtOnce() async throws {
        let view = try await self.library.openView(on: self.nested)
        _ = self.library.replace(0 ..< 0, with: "Neu\n* Oben\n", in: self.nested)
        guard case .note(let url, let place?) = self.links.target(of: "*Oben", from: self.nested) else {
            Issue.record("The heading isn't found.")
            return
        }
        #expect(url == self.nested)
        let source = try #require(self.library.live.session.documents[self.nested]?.text.string)
        #expect(String(decoding: source.utf8.dropFirst(place), as: UTF8.self).hasPrefix("* Oben") == true)
        await self.library.closeView(view)
    }

    @Test func otherTargetsSayWhatTheyAre() {
        #expect(self.links.target(of: "file:sub/b.org", from: self.first) == .note(self.nested, place: nil))
        #expect(self.links.target(of: "id:note-a", from: nil) == .note(self.first, place: nil))
        #expect(self.links.target(of: "file:a.org::*Fort", from: nil) == .partMissing(self.first, "Fort"))
        #expect(self.links.target(of: "file:a.org::#fort", from: nil) == .partMissing(self.first, "fort"))
        #expect(self.links.target(of: "id:unknown", from: self.first) == .missing)
        #expect(self.links.target(of: "file:fort.org::*Zweite", from: self.first) == .missing)
        // A link within a note needs one.
        #expect(self.links.target(of: "*Zweite", from: nil) == .missing)
        #expect(self.links.target(of: "*Zweite", from: URL(filePath: "/tmp/x.org")) == .partMissing(URL(filePath: "/tmp/x.org"), "Zweite"))
        #expect(self.links.target(of: "https://orgmode.org/a::b", from: nil) == .external(URL(string: "https://orgmode.org/a::b") ?? self.first))
    }
}
