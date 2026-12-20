import Foundation
import IntertextHost
import Testing

@testable import Internote

struct RecoveryStoreTests {
    let folder: TemporaryFolder
    let store: RecoveryStore

    init() throws {
        self.folder = try TemporaryFolder()
        self.store = RecoveryStore(directory: self.folder.url.appending(path: "Recovery", directoryHint: .isDirectory))
    }

    @Test func journalFilesAreNamedByTheDigestOfThePath() {
        let first = self.store.fileURL(for: URL(filePath: "/notes/a.org"))
        #expect(first.lastPathComponent.count == 64 + ".json".count)
        #expect(first.deletingLastPathComponent() == self.store.directory)
        #expect(first != self.store.fileURL(for: URL(filePath: "/notes/b.org")))
    }

    @Test func journalsAreWrittenReadAndRemovedInOrder() async {
        let first = RecoveryJournal(document: URL(filePath: "/notes/a.org"), base: "a")
        let second = RecoveryJournal(document: URL(filePath: "/notes/b.org"), base: "b", embeddingBase: true)
        self.store.write(first)
        self.store.write(second)
        #expect(Set(await self.store.journals().map(\.document)) == [first.document, second.document])
        self.store.remove(for: first.document)
        #expect(await self.store.journals() == [second])
    }

    @Test func otherFilesAndBrokenJournalsAreSkipped() async throws {
        #expect(await self.store.journals().isEmpty == true)
        try FileManager.default.createDirectory(at: self.store.directory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: self.store.directory.appending(path: "broken.json"))
        try Data("{}".utf8).write(to: self.store.directory.appending(path: "notes.txt"))
        #expect(await self.store.journals().isEmpty == true)
    }
}
