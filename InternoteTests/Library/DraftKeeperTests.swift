import Foundation
import Testing

@testable import Internote

@MainActor
struct DraftKeeperTests {
    static let draft = CaptureDraft(
        title: "Einkauf", text: "- [ ] Milch\n\nÄpfel", mentions: [Mention(kind: .context, name: "Home"), Mention(kind: .tag, name: "kauf")], sharing: .private)

    let folder: TemporaryFolder
    var file: URL {
        return self.folder.url.appending(path: "Sub/Draft.json")
    }

    /// Where files go that can't be read.
    var aside: URL {
        return self.folder.url.appending(path: "Aside", directoryHint: .isDirectory)
    }
    var isKept: Bool {
        return FileManager.default.fileExists(atPath: self.file.path(percentEncoded: false))
    }

    init() throws {
        self.folder = try TemporaryFolder()
    }

    func keeper(interval: Duration = .milliseconds(20)) -> DraftKeeper {
        return DraftKeeper(file: self.file, keepingIn: self.aside, interval: interval)
    }

    @Test func aDraftComesBackWhole() async {
        let keeper = self.keeper()
        #expect(keeper.restore() == nil)
        // Without a draft there is no file, and nothing to remove.
        #expect(await keeper.keep() == true)
        #expect(FileManager.default.fileExists(atPath: self.file.path(percentEncoded: false)) == false)
        keeper.draft = { Self.draft }
        #expect(await keeper.keep() == true)
        #expect(self.keeper().restore() == Self.draft)
        keeper.draft = { CaptureDraft() }
        #expect(await keeper.keep() == true)
        #expect(FileManager.default.fileExists(atPath: self.file.path(percentEncoded: false)) == false)
    }

    /// Only a context or a tag is worth keeping too.
    @Test func aDraftWithoutTextKeepsItsTags() async {
        let keeper = self.keeper()
        let draft = CaptureDraft(mentions: [Mention(kind: .tag, name: "kauf")])
        keeper.draft = { draft }
        await keeper.keep()
        #expect(self.keeper().restore() == draft)
    }

    @Test func changesAreWrittenTogetherAfterAWhile() async {
        let keeper = self.keeper()
        var reads = 0
        var text = "a"
        keeper.draft = {
            reads += 1
            return CaptureDraft(text: text)
        }
        keeper.changed()
        text = "ab"
        keeper.changed()
        #expect(self.keeper().restore() == nil)
        #expect(await waitUntil { self.keeper().restore()?.body == "ab" })
        #expect(reads == 1)
        text = "abc"
        keeper.changed()
        #expect(await waitUntil { self.keeper().restore()?.body == "abc" })
    }

    /// What is written at once takes the place of what was waiting.
    @Test func keepingNowEndsTheWait() async throws {
        let keeper = self.keeper(interval: .milliseconds(50))
        var reads = 0
        keeper.draft = {
            reads += 1
            return Self.draft
        }
        keeper.changed()
        #expect(await keeper.keep() == true)
        try await Task.sleep(for: .milliseconds(150))
        #expect(reads == 1)
    }

    @Test func aFileThatCantBeWrittenSaysSo() async throws {
        try Data("x".utf8).write(to: self.folder.url.appending(path: "Sub"))
        let keeper = self.keeper()
        keeper.draft = { Self.draft }
        #expect(await keeper.keep() == false)
        #expect(keeper.unreadable == nil)
    }

    func writeBroken() throws -> Data {
        let broken = Data(#"{"title":"Wichtig","text"#.utf8)
        try FileManager.default.createDirectory(at: self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try broken.write(to: self.file)
        return broken
    }

    /// Whatever is written next, the only copy of the earlier draft stays.
    @Test func anUnreadableDraftIsMovedAside() async throws {
        let broken = try self.writeBroken()
        let keeper = self.keeper()
        #expect(keeper.restore() == nil)
        let copy = try #require(keeper.unreadable)
        #expect(copy.deletingLastPathComponent().lastPathComponent == "Aside")
        #expect(await keeper.keep() == true)
        #expect(try Data(contentsOf: copy) == broken)
        keeper.draft = { Self.draft }
        #expect(await keeper.keep() == true)
        #expect(self.keeper().restore() == Self.draft)
        #expect(try Data(contentsOf: copy) == broken)
    }

    /// Where it can't be moved, it isn't written over either, until there is a place for it.
    @Test func anUnreadableDraftThatCantBeMovedStays() async throws {
        let broken = try self.writeBroken()
        try Data().write(to: self.folder.url.appending(path: "Aside"))
        let keeper = self.keeper()
        #expect(keeper.restore() == nil)
        #expect(keeper.unreadable == self.file)
        // There is nothing to keep, so nobody has to be asked.
        #expect(await keeper.keep() == true)
        #expect(try Data(contentsOf: self.file) == broken)
        keeper.draft = { Self.draft }
        #expect(await keeper.keep() == false)
        #expect(try Data(contentsOf: self.file) == broken)
        try FileManager.default.removeItem(at: self.folder.url.appending(path: "Aside"))
        #expect(await keeper.keep() == true)
        #expect(self.keeper().restore() == Self.draft)
        #expect(try Data(contentsOf: try #require(keeper.unreadable)) == broken)
    }

    /// The app can go away between making the note and removing the draft's file. The file knows the note then.
    @Test func aDraftKnowsTheNoteItBecame() async {
        let keeper = self.keeper()
        var draft = Self.draft
        keeper.draft = { draft }
        await keeper.startSaving(draft, as: "id-1")
        let next = self.keeper()
        next.draft = { Self.draft }
        #expect(next.isSaved(isKnown: { _ in true }) == false)
        #expect(next.restore() == Self.draft)
        #expect(next.isSaved(isKnown: { $0 == "id-1" }) == true)
        #expect(next.isSaved(isKnown: { _ in false }) == false)
        // It keeps knowing it until somebody looked, but only while it is the same draft.
        #expect(await next.keep() == true)
        let third = self.keeper()
        third.draft = { CaptureDraft(text: "Neu") }
        #expect(third.restore() == Self.draft)
        #expect(third.isSaved(isKnown: { _ in true }) == false)
        // What changed during the save is another draft.
        draft = CaptureDraft(text: "Danach")
        await keeper.keep()
        let fourth = self.keeper()
        fourth.draft = { draft }
        #expect(fourth.restore() == draft)
        #expect(fourth.isSaved(isKnown: { _ in true }) == false)
        draft = CaptureDraft()
        await keeper.finishSaving()
        #expect(self.isKept == false)
    }

    /// As in a note: a value that isn't known was written to protect it.
    @Test func anUnknownSharingIsPrivate() throws {
        let record = try JSONDecoder().decode(DraftRecord.self, from: Data(#"{"title":"","text":"x","tags":[],"sharing":"secret"}"#.utf8))
        #expect(record.draft.sharing == .private)
        #expect(DraftRecord(CaptureDraft(text: "x")).draft.sharing == nil)
    }
}
