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
        let result = await self.collect([.selection("- [ ] Milch", of: "- [ ] Milch\n\n", in: self.url("list"))])
        #expect(result.notes.map(\.source) == ["<note title=\"Einkauf\" excerpt=\"yes\">\n- [ ] Milch\n</note>"])
    }

    /// The user chose a part of the note, so its context doesn't bring the rest along, in whatever order they are added.
    @Test func aSelectionStaysOneWhenItsTagIsAttachedToo() async throws {
        let selection = AISource.selection("- [ ] Milch", of: "- [ ] Milch\n\n", in: self.url("list"))
        let context = AISource.mention(Mention(kind: .context, name: "Zwei_Orte"))
        for sources in [[selection, Self.shopping, context], [Self.shopping, context, selection], [selection, selection, Self.shopping]] {
            let result = await self.collect(sources)
            let expected = sources.filter { $0 == selection }.map { _ in "- [ ] Milch" } + ["Brot"]
            #expect(result.notes.map(\.text) == expected)
            #expect(result.notes.map(\.isExcerpt) == expected.map { $0 != "Brot" })
            #expect(result.characterCount == expected.reduce(0) { $0 + $1.count })
        }
        // The note itself, picked by hand, is another matter.
        #expect(await self.collect([selection, .note(self.url("list"))]).notes.map(\.isExcerpt) == [true, false])
        // Nor does it come along when the selection can't.
        let old = AISource.selection("Alt", of: "Alt\n", in: self.url("list"))
        #expect(await self.collect([old, context]) == AIAttachments(leftOut: ["Einkauf"]))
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
    }

    /// Also when the user picked it. A context or a tag doesn't bring it along, so nobody expects it there.
    @Test func aDeletedNoteNeverGoesAlong() async throws {
        let url = self.url("old")
        let trashed = "#+TITLE: Alt\n#+FILETAGS: :shopping:@Trash:\n\nBrot\n"
        #expect(await self.collect([.note(url)]).notes.count == 1)
        try self.base.notes.write("old.org", trashed)
        let selection = AISource.selection("Brot", of: "Brot\n", in: url)
        for sources in [[.note(url)], [selection], [selection, .note(url)], [.note(url), Self.shopping]] as [[AISource]] {
            let result = await self.collect(sources)
            #expect(result.deleted == ["Alt"])
            #expect(result.notes.contains { $0.title == "Alt" } == false)
            #expect(result.withheld.isEmpty == true && result.leftOut.isEmpty == true)
        }
        // With both, that it is private comes first.
        try self.base.notes.write("old.org", "#+INTERNOTE_SHARING: private\n" + trashed)
        for source in [.note(url), selection] {
            #expect(await self.collect([source]) == AIAttachments(withheld: ["Alt"]))
        }
    }

    /// Whichever way a private note is attached, nothing of it goes along.
    @Test(arguments: ["#+INTERNOTE_SHARING: private", "#+internote_sharing: Private", "#+INTERNOTE_SHARING: privat", "#+INTERNOTE_SHARING:"])
    func aPrivateNoteStaysHere(line: String) async throws {
        try self.base.notes.write("list.org", ":PROPERTIES:\n:ID: a\n:END:\n#+TITLE: Einkauf\n\(line)\n#+FILETAGS: :@Zwei_Orte:shopping:\n\nMilch\n")
        let url = self.url("list")
        for source in [.note(url), .selection("Milch", of: "Milch\n", in: url), .mention(Mention(kind: .context, name: "Zwei_Orte"))] as [AISource] {
            #expect(await self.collect([source]) == AIAttachments(withheld: ["Einkauf"]))
        }
        // The others still do, it takes no room, and it is named once.
        let tagged = await self.collect([.selection("Milch", of: "Milch\n", in: url), .note(url), Self.shopping], limit: 4)
        #expect(tagged.notes.map(\.title) == ["Alt"])
        #expect(tagged.withheld == ["Einkauf"])
        #expect(tagged.leftOut.isEmpty == true)
    }

    @Test func sharingTypedAMomentAgoCounts() async throws {
        let url = self.url("list")
        _ = try await self.library.openView(on: url)
        _ = self.library.editHeader(of: url) { NoteSharing.setting(.private, in: $0) }
        #expect(try self.base.notes.read("list.org").contains("SHARING") == false)
        #expect(await self.collect([.note(url)]) == AIAttachments(withheld: ["Einkauf"]))
        _ = self.library.editHeader(of: url) { NoteSharing.setting(.public, in: $0) }
        #expect(await self.collect([.note(url), .selection("Milch", of: "Milch\n\n", in: url)]).notes.map(\.sharing) == [.public, .public])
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
        let result = await self.collect([Self.shopping, .note(self.url("missing")), .selection("x", of: "x", in: self.url("away"))])
        #expect(result.notes.map(\.title) == ["Einkauf"])
        #expect(result.leftOut == ["missing", "away", "Alt"])
    }

    // MARK: - While a note and its file differ

    /// The note is open with edits, and another app wrote its file.
    func disagree(open: String, file: String) async throws -> URL {
        let url = try self.base.notes.write("two.org", "#+INTERNOTE_SHARING: \(open)\n#+TITLE: Zwei\n\nAlt\n")
        await self.library.scan()
        _ = try await self.library.openView(on: url)
        _ = self.library.replace(0 ..< 0, with: "", in: url)
        _ = self.library.editHeader(of: url) { NoteTitle.setting("Meins", in: $0) }
        try self.base.notes.write("two.org", "#+INTERNOTE_SHARING: \(file)\n#+TITLE: Fremd\n\nFremdes\n")
        return url
    }

    /// Whichever side is private protects both, also before anyone noticed that the file changed.
    @Test(arguments: [("public", "private"), ("private", "public"), ("private", "private")], [true, false])
    func thePrivateSideOfAConflictCounts(sides: (open: String, file: String), isNoticed: Bool) async throws {
        let url = try await self.disagree(open: sides.open, file: sides.file)
        if isNoticed == true {
            await self.library.scan()
            #expect(self.library.conflicts == [url])
        }
        for source in [.note(url), .selection("Alt", of: "Alt\n", in: url)] as [AISource] {
            #expect(await self.collect([source]) == AIAttachments(withheld: ["Meins"]))
        }
        #expect(await self.library.current(url)?.sharing(standard: .public) == .private)
    }

    @Test func aConflictStaysOutUntilItIsSettled() async throws {
        let url = try await self.disagree(open: "public", file: "public")
        await self.library.scan()
        for source in [.note(url), .selection("Alt", of: "Alt\n", in: url)] as [AISource] {
            #expect(await self.collect([source]) == AIAttachments(leftOut: ["Meins"]))
        }
        _ = await self.library.resolveConflict(in: url, keepingEdits: true)
        let kept = await self.collect([.note(url)]).notes
        #expect(kept.map(\.title) == ["Meins"])
        #expect(kept.map(\.text) == ["Alt"])
    }

    @Test(arguments: [("private", true), ("public", false)])
    func settlingAConflictDecidesAboutTheSharing(file: String, isWithheld: Bool) async throws {
        let url = try await self.disagree(open: "public", file: file)
        await self.library.scan()
        _ = await self.library.resolveConflict(in: url, keepingEdits: false)
        let result = await self.collect([.note(url)])
        #expect(result.withheld == (isWithheld == true ? ["Fremd"] : []))
        #expect(result.notes.map(\.text) == (isWithheld == true ? [] : ["Fremdes"]))
    }

    /// The setting counts for the side that says nothing.
    @Test func aSilentSideHasTheStandard() async throws {
        let url = try await self.disagree(open: "public", file: "public")
        try self.base.notes.write("two.org", "Fremdes\n")
        let note = try #require(await self.library.current(url))
        #expect(NoteSharing.allCases.map { note.sharing(standard: $0) } == NoteSharing.allCases)
        // A file that is gone or can't be read says nothing at all.
        try self.base.notes.remove("two.org")
        #expect(await self.library.current(url)?.isUnsettled == false)
    }

    // MARK: - One moment

    /// Another app replaced the file, and the index and the workspace still have the old one.
    @Test func nothingOfTheOldVersionGoesAlong() async throws {
        let url = try self.base.notes.write("swap.org", "#+INTERNOTE_SHARING: private\n#+TITLE: Geheimer Titel\n#+FILETAGS: :geheim:shopping:\n\nGeheimer Text\n")
        await self.library.scan()
        await self.indexer.flush()
        try self.base.notes.write("swap.org", "#+INTERNOTE_SHARING: public\n#+FILETAGS: :shopping:\n\nNeuer Text\n")
        for source in [.note(url), Self.shopping] as [AISource] {
            let note = try #require(await self.collect([source]).notes.first { $0.url == url })
            #expect(note.title == "Neuer Text")
            #expect(note.source.localizedCaseInsensitiveContains("geheim") == false)
            #expect(note.sharing == .public)
        }
        let excerpt = await self.collect([.selection("Geheimer", of: "Geheimer Text\n", in: url)])
        #expect(excerpt == AIAttachments(leftOut: ["Neuer Text"]))
    }

    @Test func aNoteThatLostItsTagStaysOut() async throws {
        try self.base.notes.write("old.org", "#+TITLE: Alt\n\nBrot\n")
        let result = await self.collect([Self.shopping])
        #expect(result.notes.map(\.title) == ["Einkauf"])
        #expect(result.leftOut.isEmpty == true)
    }

    @Test func anUnsavedTitleGoesAlong() async throws {
        let url = self.url("list")
        _ = try await self.library.openView(on: url)
        _ = self.library.setTitle("Neu", in: url)
        #expect(await self.collect([.note(url)]).notes.map(\.title) == ["Neu"])
        #expect(await self.collect([.selection("Milch", of: "Milch\n\n", in: url)]).notes.map(\.title) == ["Neu"])
    }

    @Test func notesOutsideTheFolderStayThere() async throws {
        let other = try NoteFolder()
        let url = try other.write("a.org", "Fremd\n")
        #expect(await self.collect([.note(url)]).notes.isEmpty == true)
        #expect(await self.library.current(url) == nil)
    }

    @Test(arguments: SourceLinesTests.mixed)
    func aPrivateNoteStaysHereWhateverItsLineEndings(first: String, second: String) async throws {
        let url = try self.base.notes.write("mac.org", "#+TITLE: Mac\(first)#+INTERNOTE_SHARING: private\(second)\(second)Body")
        let result = await AttachmentCollector(library: self.library, store: nil, standardSharing: .public).attachments(for: [.note(url)])
        #expect(result == AIAttachments(withheld: ["Mac"]))
    }

    /// Nobody knows then which notes are missing, so it is said for which names they are.
    @Test func withoutAnIndexTheNotesOfTagsAreUnknown() async {
        let collector = AttachmentCollector(library: self.library, store: nil)
        #expect(await collector.attachments(for: [Self.shopping]) == AIAttachments(unsearched: [Mention(kind: .tag, name: "Shopping")]))
        #expect(await collector.attachments(for: []) == AIAttachments())
    }

    @Test(arguments: [IndexFailure.busy, IndexFailure.unreadable])
    func aSearchThatFailsIsNoEmptyGroup(error: SQLiteError) async throws {
        let failure = IndexFailure()
        let store = try NoteIndexStore(url: self.base.recovery.url.appending(path: "failing.sqlite"), willUse: failure.check)
        let collector = AttachmentCollector(library: self.library, store: store)
        failure.set(error)
        let result = await collector.attachments(for: [.note(self.url("list")), Self.shopping])
        // What the user picked by hand is known without the index.
        #expect(result.notes.map(\.title) == ["Einkauf"])
        #expect(result.unsearched == [Mention(kind: .tag, name: "Shopping")])
        failure.set(nil)
        #expect(await collector.attachments(for: [Self.shopping]).unsearched.isEmpty == true)
    }

    @Test func thereIsNoLimitOfNotes() async throws {
        for index in 0 ..< NoteIndexStore.searchLimit + 5 {
            try await self.indexer.store.upsert(NoteRecord.testing(path: "\(index).org", tags: ["many"]))
        }
        #expect(try await self.indexer.store.notes(matching: .tag("many"), limit: nil).count == NoteIndexStore.searchLimit + 5)
        #expect(try await self.indexer.store.notes(matching: .tag("many")).count == NoteIndexStore.searchLimit)
    }
}
