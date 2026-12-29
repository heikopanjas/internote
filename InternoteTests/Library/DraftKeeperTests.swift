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

    init() throws {
        self.folder = try TemporaryFolder()
    }

    func keeper(interval: Duration = .milliseconds(20)) -> DraftKeeper {
        return DraftKeeper(file: self.file, interval: interval)
    }

    @Test func aDraftComesBackWhole() async {
        let keeper = self.keeper()
        #expect(keeper.kept() == nil)
        // Without a draft there is no file, and nothing to remove.
        #expect(await keeper.keep() == true)
        #expect(FileManager.default.fileExists(atPath: self.file.path(percentEncoded: false)) == false)
        keeper.draft = { Self.draft }
        #expect(await keeper.keep() == true)
        #expect(self.keeper().kept() == Self.draft)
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
        #expect(keeper.kept() == draft)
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
        #expect(keeper.kept() == nil)
        #expect(await waitUntil { keeper.kept()?.body == "ab" })
        #expect(reads == 1)
        text = "abc"
        keeper.changed()
        #expect(await waitUntil { keeper.kept()?.body == "abc" })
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

    @Test func aFileThatCantBeWrittenOrReadSaysSo() async throws {
        try Data("x".utf8).write(to: self.folder.url.appending(path: "Sub"))
        let keeper = self.keeper()
        keeper.draft = { Self.draft }
        #expect(await keeper.keep() == false)
        let broken = self.folder.url.appending(path: "Broken.json")
        try Data("{".utf8).write(to: broken)
        #expect(DraftKeeper(file: broken, interval: .zero).kept() == nil)
    }

    /// As in a note: a value that isn't known was written to protect it.
    @Test func anUnknownSharingIsPrivate() throws {
        let record = try JSONDecoder().decode(DraftRecord.self, from: Data(#"{"title":"","text":"x","tags":[],"sharing":"secret"}"#.utf8))
        #expect(record.draft.sharing == .private)
        #expect(DraftRecord(CaptureDraft(text: "x")).draft.sharing == nil)
    }
}
