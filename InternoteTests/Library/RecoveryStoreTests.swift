import Foundation
import IntertextCore
import IntertextHost
import IntertextText
import Testing

@testable import Internote

struct RecoveryStoreTests {
    let folder: TemporaryFolder
    let store: RecoveryStore

    init() throws {
        self.folder = try TemporaryFolder()
        self.store = RecoveryStore(directory: self.folder.url.appending(path: "Recovery", directoryHint: .isDirectory))
    }

    /// Writes a file of the recovery folder as another version of the app might have.
    func write(_ data: Data, to name: String) throws {
        try FileManager.default.createDirectory(at: self.store.directory, withIntermediateDirectories: true)
        try data.write(to: self.store.directory.appending(path: name))
    }

    func unreadable() -> [String] {
        return (try? FileManager.default.contentsOfDirectory(atPath: self.store.unreadableDirectory.path(percentEncoded: false))) ?? []
    }

    @Test func filesAreNamedByTheDigestOfThePath() {
        let first = self.store.fileURL(for: URL(filePath: "/notes/a.org"))
        #expect(first.lastPathComponent.count == 64 + ".json".count)
        #expect(first.deletingLastPathComponent() == self.store.directory)
        #expect(first != self.store.fileURL(for: URL(filePath: "/notes/b.org")))
    }

    @Test func recordsAreWrittenReadAndRemovedInOrder() async {
        let first = RecoveryRecord(document: URL(filePath: "/notes/a.org"), baseDigest: RecoveryJournal.digest(of: "a"), text: "ab")
        let second = RecoveryRecord(document: URL(filePath: "/notes/b.org"), baseDigest: nil, text: "b")
        self.store.write(first)
        self.store.write(second)
        let records = await self.store.records()
        #expect(records.count == 2)
        #expect(records.contains(first) == true)
        #expect(records.contains(second) == true)
        self.store.remove(for: first.document)
        #expect(await self.store.records() == [second])
    }

    @Test func writingSaysWhetherTheRecordIsOnDisk() async throws {
        let record = RecoveryRecord(document: URL(filePath: "/notes/a.org"), baseDigest: nil, text: "a")
        let write = { (store: RecoveryStore) in
            return await withCheckedContinuation { continuation in
                store.write(record) { continuation.resume(returning: $0) }
            }
        }
        #expect(await write(self.store) == true)
        // A folder can't be made below a file.
        try self.write(Data(), to: "file")
        #expect(await write(RecoveryStore(directory: self.store.directory.appending(path: "file"))) == false)
    }

    @Test func filesWithoutATextAreSetAsideOnce() async throws {
        #expect(await self.store.records().isEmpty == true)
        try self.write(Data("not json".utf8), to: "broken.json")
        try self.write(Data("{}".utf8), to: "notes.txt")
        try FileManager.default.createDirectory(at: self.store.directory.appending(path: "folder.json"), withIntermediateDirectories: true)
        #expect(await self.store.records().isEmpty == true)
        #expect(self.unreadable().contains { $0.hasSuffix("-broken.json") } == true)
        #expect(self.unreadable().count == 2)
        #expect(await self.store.records().isEmpty == true)
        #expect(self.unreadable().count == 2)
    }

    @Test func journalsOfEarlierVersionsRestoreTheirText() async throws {
        let note = self.folder.url.appending(path: "a.org")
        try Data("alt\n".utf8).write(to: note)
        let journal = RecoveryJournal(
            document: note, base: "alt\n", entries: [RecoveryEntry(revision: SourceRevision(1), replacements: [TextReplacement(range: 0 ..< 3, text: "neu")])])
        try self.write(JSONEncoder().encode(journal), to: "a.json")
        #expect(await self.store.records() == [RecoveryRecord(document: note, baseDigest: RecoveryJournal.digest(of: "alt\n"), text: "neu\n")])
        // Without a file, the journal has its own base.
        let gone = RecoveryJournal(document: self.folder.url.appending(path: "b.org"), base: "b\n", embeddingBase: true)
        try self.write(JSONEncoder().encode(gone), to: "a.json")
        #expect(await self.store.records() == [RecoveryRecord(document: gone.document, baseDigest: nil, text: "b\n")])
        // Its edits fit only the text they started from.
        try Data("anders\n".utf8).write(to: note)
        try self.write(JSONEncoder().encode(journal), to: "a.json")
        #expect(await self.store.records().isEmpty == true)
        #expect(self.unreadable().count == 1)
    }
}
