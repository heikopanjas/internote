import Foundation
import IntertextHost
import Testing

@testable import Internote

/// A folder with everything that makes notes difficult, at once: files that can't be read, IDs that are used twice, line endings of other systems,
/// and deleted notes. Each case says which error it has to cause, and the index has to be the one a new start would build.
@MainActor
struct DifficultNotesTests {
    /// Why a note can't be read.
    enum Obstacle: String, CaseIterable, Sendable {
        case latin
        case locked
        case folder
        case missing
        case outside

        /// The error of everything that needs the text of the note.
        func isExpected(_ error: LibraryError?, for url: URL) -> Bool {
            switch (self, error) {
                case (.latin, .unreadable(let reason)?):
                    return reason == "The file isn't UTF-8 text."
                case (.locked, .unreadable(let reason)?):
                    return reason.contains("permission")
                case (.folder, .unknownNote(let unknown)?), (.missing, .unknownNote(let unknown)?), (.outside, .unknownNote(let unknown)?):
                    return unknown == url.standardizedFileURL
                default:
                    return false
            }
        }
    }

    static let readable: [String: String] = [
        "plain.org": ":PROPERTIES:\n:ID: plain\n:END:\n#+TITLE: Milch\n#+FILETAGS: :@Haus:kauf:\n\n- [ ] Milch\n",
        "twice-1.org": ":PROPERTIES:\n:ID: zwei\n:END:\n#+TITLE: Zwilling eins\n\nMilch\n",
        "twice-2.org": ":PROPERTIES:\r\n:ID: zwei\r\n:END:\r\n#+TITLE: Zwilling zwei\r\n\r\nMilch\r\n",
        "headings.org": "#+TITLE: Teile\n* Eins\n:PROPERTIES:\n:ID: kopf\n:END:\n* Zwei\n:PROPERTIES:\n:ID: kopf\n:END:\n* Drei\n:PROPERTIES:\n:ID: zwei\n:END:\nMilch\n",
        "crlf.org": ":PROPERTIES:\r\n:ID: crlf\r\n:END:\r\n#+TITLE: Aus Windows\r\n#+FILETAGS: :@Haus:kauf:\r\n#+INTERNOTE_SHARING: private\r\n\r\n* Teil\r\nMilch\r\n",
        "cr.org": ":PROPERTIES:\r:ID: cr\r:END:\r#+TITLE: Vom alten Mac\r#+FILETAGS: @Haus kauf\r\rMilch\r",
        "deleted.org": ":PROPERTIES:\r\n:ID: weg\r\n:END:\r\n#+TITLE: Gelöscht\r\n#+FILETAGS: :@Trash:kauf:\r\n\r\nMilch\r\n",
        "deleted-twin.org": ":PROPERTIES:\n:ID: plain-twin\n:END:\n#+TITLE: Gelöschter Zwilling\n#+FILETAGS: :@Trash:\n\nMilch\n",
        "twin.org": ":PROPERTIES:\n:ID: plain-twin\n:END:\n#+TITLE: Lebender Zwilling\n\nMilch\n",
        "bom.org": "\u{FEFF}:PROPERTIES:\n:ID: marke\n:END:\n#+TITLE: Mit Marke\n#+FILETAGS: :marke:\n\nMilch\n", "empty.org": "", "sub/deep.org": "#+TITLE: Tief\n\nMilch\n"
    ]
    static let deleted: Set<String> = ["deleted.org", "deleted-twin.org"]

    let base: NoteIndexerTests
    let library: NotesLibrary
    let indexer: NoteIndexer
    let outside: TemporaryFolder

    init() async throws {
        self.base = try NoteIndexerTests()
        self.outside = try TemporaryFolder()
        for (path, text) in Self.readable {
            try self.base.notes.write(path, text)
        }
        try Data([0x47, 0x72, 0xFC, 0xDF, 0x65, 0x0A]).write(to: self.base.notes.url("latin.org"))
        try self.base.notes.write("locked.org", "#+TITLE: Verschlossen\n\nMilch\n")
        try self.base.notes.setPermissions(0, of: "locked.org")
        try FileManager.default.createDirectory(at: self.base.notes.url("folder.org"), withIntermediateDirectories: true)
        (self.library, self.indexer) = try self.base.make()
        await self.library.scan()
        await self.indexer.reconcile()
    }

    func finish() async throws {
        await self.library.shutDown()
        await self.indexer.shutDown()
    }

    func url(_ obstacle: Obstacle) throws -> URL {
        guard obstacle == .outside else {
            return self.base.notes.url("\(obstacle.rawValue).org")
        }
        let url = self.outside.url.appending(path: "outside.org", directoryHint: .notDirectory)
        try Data("- [ ] Fremd\n".utf8).write(to: url)
        return url
    }

    /// The bytes and the modification date of every file, so nothing changes unseen.
    func files() throws -> [String: String] {
        var found: [String: String] = [:]
        for path in Self.readable.keys.sorted() + ["latin.org"] {
            let url = self.base.notes.url(path)
            let date = try FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))[.modificationDate] as? Date
            found[path] = "\(NoteFiles.version(of: try Data(contentsOf: url)).value) \(date?.timeIntervalSince1970 ?? 0)"
        }
        return found
    }

    // MARK: - Files that can't be read

    /// Whatever is asked of such a note fails with its reason, and leaves everything as it is.
    @Test(arguments: Obstacle.allCases)
    func aNoteThatCantBeReadIsRefused(obstacle: Obstacle) async throws {
        let url = try self.url(obstacle)
        let before = try self.files()
        let recycler = RecyclerSpy()
        let library = self.library
        let requests: [(String, () async throws -> Void)] = [
            ("open", { _ = try await library.openView(on: url) }), ("delete", { try await library.setTrashed(true, in: url) }),
            ("put back", { try await library.setTrashed(false, in: url) }), ("recycle", { try await library.recycle(url, at: DiskVersion("1"), with: recycler) })
        ]
        for (name, request) in requests {
            let error = await #expect(throws: LibraryError.self, "\(name)") {
                try await request()
            }
            #expect(obstacle.isExpected(error, for: url) == true, "\(name): \(String(describing: error))")
        }
        #expect(await library.current(url) == nil)
        #expect(library.live.session.documents.isEmpty == true)
        #expect(recycler.recycled.isEmpty == true)
        #expect(try self.files() == before)
        #expect(try await self.indexer.store.paths() == Set(Self.readable.keys))
        try await self.finish()
    }

    /// Nobody knows what is in a note that was readable before, so its row stays until the file says something else.
    @Test(arguments: ["bytes", "permission", "folder"])
    func aNoteThatCantBeReadAnymoreKeepsItsRow(way: String) async throws {
        let path = "sub/deep.org"
        let url = self.base.notes.url(path)
        switch way {
            case "bytes":
                try Data([0xFF, 0xFE, 0x00]).write(to: url)
            case "permission":
                try self.base.notes.setPermissions(0, of: path)
            default:
                try self.base.notes.setPermissions(0, of: "sub")
        }
        await self.library.scan()
        await self.indexer.reconcile()
        #expect(try await self.indexer.store.search("tief", in: .all).map(\.path) == [path])
        let error = await #expect(throws: LibraryError.self) {
            _ = try await self.library.openView(on: url)
        }
        #expect(error?.reason?.isEmpty == false)
        // Readable again, with another text.
        try self.base.notes.setPermissions(0o755, of: "sub")
        try self.base.notes.setPermissions(0o644, of: path)
        try self.base.notes.write(path, "#+TITLE: Wieder da\n\nMilch\n")
        await self.library.scan()
        #expect(try await self.base.isUpToDate(self.indexer) == true)
        #expect(try await self.indexer.store.search("wieder", in: .all).map(\.path) == [path])
        #expect(try await self.indexer.store.search("tief", in: .all).isEmpty == true)
        // And gone.
        try self.base.notes.remove(path)
        await self.library.scan()
        #expect(try await self.base.isUpToDate(self.indexer) == true)
        try await self.finish()
    }

    // MARK: - IDs

    /// Any of several would be a guess, whatever their line endings, also when one is a heading or in the Trash.
    @Test(arguments: ["id:zwei", "id:kopf", "id:plain-twin", "id:ZWEI", "id:zwei::*Drei"])
    func anIDThatIsUsedTwiceLeadsNowhere(link: String) async throws {
        #expect(NoteLinks(library: self.library).target(of: link, from: nil) == .ambiguous)
        #expect(await NoteLinks(library: self.library).currentTarget(of: link, from: nil) == .ambiguous)
        try await self.finish()
    }

    @Test func aHeadingWhoseIDIsUsedTwiceGetsNoLink() async throws {
        let before = try self.files()
        let url = self.base.notes.url("headings.org")
        let headings = self.library.headings(of: url)
        #expect(headings.count == 3)
        for heading in headings {
            await #expect(throws: LibraryError.unusableID, "\(heading.title)") {
                _ = try await self.library.makeID(for: heading, in: url)
            }
        }
        #expect(try self.files() == before)
        // A note that shares its ID is named by its file instead.
        #expect(self.library.linkTarget(to: self.base.notes.url("twice-2.org"), from: nil) == "file:twice-2.org")
        #expect(self.library.linkTarget(to: self.base.notes.url("crlf.org"), from: nil) == "id:crlf")
        try await self.finish()
    }

    // MARK: - The mark at the start of a file

    /// Some editors on Windows start a file with a byte order mark. Emacs doesn't show it and keeps it, and so does Internote: it hides neither the ID
    /// nor the title, and nothing is ever written in front of it.
    @Test func aByteOrderMarkStaysWhereItIs() async throws {
        let url = self.base.notes.url("bom.org")
        #expect(NoteLinks(library: self.library).target(of: "id:marke", from: nil) == .note(url, place: nil))
        let view = try await self.library.openView(on: url)
        let source = try #require(self.library.live.session.documents[url]?.text.string)
        #expect(source.hasPrefix(":PROPERTIES:\n") == true)
        let end = source.utf8.count
        _ = self.library.replace(end ..< end, with: "Brot\n", in: url)
        #expect(await self.library.save(url) == .saved)
        let expected = NoteFiles.byteOrderMark + Data((source + "Brot\n").utf8)
        #expect(try Data(contentsOf: url) == expected)
        // The app knows its own file again, so nothing looks like a change of another app.
        await self.library.handle([FileWatcher.Event(url: url, needsRescan: false)])
        #expect(self.library.conflicts.isEmpty == true)
        #expect(self.library.live.isDirty(url) == false)
        await self.library.closeView(view)
        #expect(try await self.base.isUpToDate(self.indexer) == true)
        try await self.finish()
    }

    // MARK: - All together

    @Test func theIndexIsTheOneANewStartBuilds() async throws {
        #expect(try await self.base.isUpToDate(self.indexer) == true)
        let store = self.indexer.store
        let living = Set(Self.readable.keys).subtracting(Self.deleted)
        #expect(Set(try await store.notes(in: .all).map(\.path)) == living)
        #expect(Set(try await store.notes(in: .trash).map(\.path)) == Self.deleted)
        #expect(Set(try await store.search("milch", in: .all).map(\.path)) == living.subtracting(["empty.org"]))
        for filter in [NoteFilter.context("haus"), .tag("kauf")] {
            #expect(Set(try await store.notes(in: filter).map(\.path)) == ["plain.org", "crlf.org", "cr.org"], "\(filter)")
        }
        let titles = Dictionary(uniqueKeysWithValues: try await store.notes(in: .all).map { ($0.path, $0.title) })
        #expect(titles["crlf.org"] == "Aus Windows")
        #expect(titles["cr.org"] == "Vom alten Mac")
        #expect(titles["bom.org"] == "Mit Marke")
        #expect(try await store.notes(in: .tag("marke")).map(\.path) == ["bom.org"])
        #expect(try await store.notes(in: .all).first { $0.path == "crlf.org" }?.sharing == .private)
        try await self.finish()
    }

    /// Looking at a note is no change, whatever its line endings and IDs are.
    @Test func openingAndClosingEveryNoteChangesNothing() async throws {
        let before = try self.files()
        for path in Self.readable.keys.sorted() {
            let view = try await self.library.openView(on: self.base.notes.url(path))
            #expect(await self.library.closeView(view) == .saved)
        }
        #expect(try self.files() == before)
        #expect(try await self.base.isUpToDate(self.indexer) == true)
        try await self.finish()
    }

    /// Deleting and putting back each of them keeps the index right on the way, and the text without the tag comes back.
    @Test func deletingAndPuttingBackKeepsTheIndexRight() async throws {
        for path in Self.readable.keys.sorted() where Self.deleted.contains(path) == false {
            let url = self.base.notes.url(path)
            try await self.library.setTrashed(true, in: url)
            #expect(try await self.base.isUpToDate(self.indexer) == true, "\(path)")
            #expect(try await self.indexer.store.notes(in: .trash).contains { $0.path == path } == true, "\(path)")
            try await self.library.setTrashed(false, in: url)
            #expect(try await self.base.isUpToDate(self.indexer) == true, "\(path)")
            #expect(try await self.indexer.store.notes(in: .all).contains { $0.path == path } == true, "\(path)")
        }
        #expect(try Data(contentsOf: self.base.notes.url("crlf.org")) == Data((Self.readable["crlf.org"] ?? "").utf8))
        // Tags with a space between them get the colons org writes, once they are changed.
        #expect(try self.base.notes.read("cr.org") == Self.readable["cr.org"]?.replacing("@Haus kauf", with: ":@Haus:kauf:"))
        #expect(try Data(contentsOf: self.base.notes.url("bom.org")).starts(with: NoteFiles.byteOrderMark) == true)
        try await self.finish()
    }
}
