import Foundation
import Testing

@testable import Internote

struct FileWatcherTests {
    let notes: NoteFolder

    init() throws {
        self.notes = try NoteFolder()
    }

    /// The first batch that contains `url`.
    func batch(containing url: URL, in watcher: FileWatcher) async -> [FileWatcher.Event]? {
        for await batch in watcher.events where batch.contains(where: { NoteFiles.normalized($0.url) == url }) == true {
            return batch
        }
        return nil
    }

    @Test func fileChangesArriveAsFileEvents() async throws {
        let watcher = FileWatcher(folder: self.notes.url, latency: 0.05)
        defer { watcher.stop() }
        let url = try self.notes.write("a.org", "a")
        let batch = try #require(await self.batch(containing: url, in: watcher))
        #expect(batch.first { NoteFiles.normalized($0.url) == url }?.needsRescan == false)
    }

    @Test func folderChangesAskForARescan() async throws {
        let watcher = FileWatcher(folder: self.notes.url, latency: 0.05)
        defer { watcher.stop() }
        let folder = self.notes.url.appending(path: "sub", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let batch = try #require(await self.batch(containing: folder, in: watcher))
        #expect(batch.first { NoteFiles.normalized($0.url) == folder }?.needsRescan == true)
    }

    @Test func stoppingEndsTheEventsAndCanRepeat() async {
        let watcher = FileWatcher(folder: self.notes.url, latency: 0.05)
        watcher.stop()
        watcher.stop()
        var batches = 0
        for await _ in watcher.events {
            batches += 1
        }
        #expect(batches == 0)
    }
}
