import Foundation
import IntertextHost
import Testing

@testable import Internote

/// What exactly goes along with a message.
@MainActor
struct AttachmentCollectorTests {
    let base: NoteIndexerTests
    let library: NotesLibrary
    let indexer: NoteIndexer

    init() async throws {
        self.base = try NoteIndexerTests()
        try self.base.notes.write("list.org", ":PROPERTIES:\n:ID: a\n:END:\n#+TITLE: Einkauf\n#+FILETAGS: :@Zwei_Orte:shopping:\n\n* Liste\n- [ ] Milch\n\n")
        try self.base.notes.write("old.org", "#+TITLE: Alt\n#+FILETAGS: :shopping:\n\nBrot\n")
        try self.base.notes.write("gone.org", "#+TITLE: Weg\n#+FILETAGS: :shopping:@Trash:\n\nGeheim\n")
        try self.base.notes.write("other.org", "Etwas anderes\n")
        for (index, name) in ["other", "old", "gone", "list"].enumerated() {
            let path = self.base.notes.url("\(name).org").path(percentEncoded: false)
            try FileManager.default.setAttributes([.modificationDate: Self.date(day: index + 1)], ofItemAtPath: path)
        }
        (self.library, self.indexer) = try self.base.make()
        await self.library.scan()
        await self.indexer.flush()
    }

    static func date(day: Int) -> Date {
        return Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: day, hour: 12)) ?? .distantPast
    }

    func url(_ name: String) -> URL {
        return self.base.notes.url("\(name).org")
    }

    func collect(_ sources: [AISource], limit: Int = AttachmentCollector.standardLimit) async -> AIAttachments {
        return await AttachmentCollector(library: self.library, store: self.indexer.store, limit: limit).attachments(for: sources)
    }

    static let shopping = AISource.mention(Mention(kind: .tag, name: "Shopping"))

    @Test func theOpenNoteGoesAlongWithoutItsHeader() async {
        let result = await self.collect([.note(self.url("list")), .note(self.url("list"))])
        #expect(result.notes.map(\.source) == ["<note title=\"Einkauf\" contexts=\"Zwei Orte\" tags=\"shopping\" modified=\"2026-12-04\">\n* Liste\n- [ ] Milch\n</note>"])
        #expect(result.leftOut.isEmpty == true)
        #expect(result.characterCount == 19)
        #expect(await self.collect([.note(self.url("other"))]).notes.map(\.source) == ["<note title=\"Etwas anderes\" modified=\"2026-12-01\">\nEtwas anderes\n</note>"])
    }

    @Test func aSelectionGoesAlongAlone() async {
        let result = await self.collect([.selection("- [ ] Milch", in: self.url("list"))])
        #expect(result.notes.map(\.source) == ["<note title=\"Einkauf\" excerpt=\"yes\">\n- [ ] Milch\n</note>"])
    }

    @Test func editsThatAreNotSavedYetGoAlong() async throws {
        _ = try await self.library.openView(on: self.url("other"))
        _ = self.library.replace(0 ..< 0, with: "Neu: ", in: self.url("other"))
        let text = try #require(await self.collect([.note(self.url("other"))]).notes.first?.text)
        #expect(text.hasSuffix("Neu: Etwas anderes") == true)
        #expect(try self.base.notes.read("other.org").contains("Neu") == false)
    }

    /// The newest first, each once, and never a deleted one.
    @Test func theNotesOfATagGoAlong() async {
        let result = await self.collect([.note(self.url("old")), Self.shopping, .mention(Mention(kind: .context, name: "zwei-orte"))])
        #expect(result.notes.map(\.title) == ["Alt", "Einkauf"])
        #expect(await self.collect([Self.shopping]).notes.map(\.title) == ["Einkauf", "Alt"])
        #expect(await self.collect([.mention(Mention(kind: .tag, name: "nothing"))]) == AIAttachments())
        #expect(await self.collect([.mention(NoteTrash.mention)]).notes.isEmpty == true)
    }

    @Test func aNoteDeletedAMomentAgoStaysOut() async throws {
        // The index still has it as it was.
        try self.base.notes.write("old.org", "#+TITLE: Alt\n#+FILETAGS: :shopping:@Trash:\n\nBrot\n")
        let result = await self.collect([Self.shopping])
        #expect(result.notes.map(\.title) == ["Einkauf"])
        #expect(result.leftOut.isEmpty == true)
        // Opened by the user, it goes along like any other.
        #expect(await self.collect([.note(self.url("old"))]).notes.map(\.contexts) == [[]])
    }

    /// Whichever way a private note is attached, nothing of it goes along.
    @Test(arguments: ["#+INTERNOTE_SHARING: private", "#+internote_sharing: Private", "#+INTERNOTE_SHARING: privat", "#+INTERNOTE_SHARING:"])
    func aPrivateNoteStaysHere(line: String) async throws {
        try self.base.notes.write("list.org", ":PROPERTIES:\n:ID: a\n:END:\n#+TITLE: Einkauf\n\(line)\n#+FILETAGS: :@Zwei_Orte:shopping:\n\nMilch\n")
        let url = self.url("list")
        for source in [.note(url), .selection("Milch", in: url), .mention(Mention(kind: .context, name: "Zwei_Orte"))] as [AISource] {
            #expect(await self.collect([source]) == AIAttachments(withheld: ["Einkauf"]))
        }
        // The others still do, it takes no room, and it is named once.
        let tagged = await self.collect([.selection("Milch", in: url), .note(url), Self.shopping], limit: 4)
        #expect(tagged.notes.map(\.title) == ["Alt"])
        #expect(tagged.withheld == ["Einkauf"])
        #expect(tagged.leftOut.isEmpty == true)
    }

    @Test func sharingTypedAMomentAgoCounts() async throws {
        let url = self.url("list")
        _ = try await self.library.openView(on: url)
        _ = self.library.setKeyword(NoteSharing.keyword, to: "private", in: url)
        #expect(try self.base.notes.read("list.org").contains("SHARING") == false)
        #expect(await self.collect([.note(url)]) == AIAttachments(withheld: ["Einkauf"]))
        _ = self.library.setKeyword(NoteSharing.keyword, to: "public", in: url)
        #expect(await self.collect([.note(url), .selection("x", in: url)]).notes.map(\.sharing) == [.public, .public])
    }

    @Test(arguments: NoteSharing.allCases)
    func theSettingDecidesForNotesThatDontSay(sharing: NoteSharing) async throws {
        try self.base.notes.write("old.org", "#+INTERNOTE_SHARING: protected\n#+TITLE: Alt\n#+FILETAGS: :shopping:\n\nBrot\n")
        let result = await AttachmentCollector(library: self.library, store: self.indexer.store, standardSharing: sharing).attachments(for: [Self.shopping])
        #expect(result.notes.map(\.sharing) == (sharing == .private ? [.protected] : [sharing, .protected]))
        #expect(result.withheld == (sharing == .private ? ["Einkauf"] : []))
        #expect(await self.collect([.note(self.url("list"))]).notes.map(\.sharing) == [.protected])
    }

    @Test func whatDoesNotFitIsNamed() async {
        // The newest one is too long, the older one fits.
        let result = await self.collect([Self.shopping], limit: 10)
        #expect(result.notes.map(\.title) == ["Alt"])
        #expect(result.leftOut == ["Einkauf"])
        // Without any room the rest isn't read, but what was picked by hand goes along.
        let full = await self.collect([.note(self.url("other")), Self.shopping], limit: 5)
        #expect(full.notes.map(\.title) == ["Etwas anderes"])
        #expect(full.leftOut == ["Einkauf", "Alt"])
    }

    @Test func aNoteThatCantBeReadIsNamed() async throws {
        try self.base.notes.remove("old.org")
        let result = await self.collect([Self.shopping, .note(self.url("missing")), .selection("x", in: self.url("away"))])
        #expect(result.notes.map(\.title) == ["Einkauf"])
        #expect(result.leftOut == ["missing", "away", "Alt"])
    }

    @Test func withoutAnIndexTagsHaveNoNotes() async {
        let collector = AttachmentCollector(library: self.library, store: nil)
        #expect(await collector.attachments(for: [Self.shopping]) == AIAttachments())
    }

    @Test func thereIsNoLimitOfNotes() async throws {
        for index in 0 ..< NoteIndexStore.searchLimit + 5 {
            try await self.indexer.store.upsert(NoteRecord.testing(path: "\(index).org", tags: ["many"]))
        }
        #expect(try await self.indexer.store.notes(matching: .tag("many"), limit: nil).count == NoteIndexStore.searchLimit + 5)
        #expect(try await self.indexer.store.notes(matching: .tag("many")).count == NoteIndexStore.searchLimit)
    }
}
