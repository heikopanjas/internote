import Foundation
import IntertextCore
import IntertextHost
import IntertextWorkspace

/// Keeps the note index in step with the library: every indexed note becomes a row, every removed note leaves.
///
/// The parsed note and the version of its file are taken together when the event arrives, so a row never mixes one version with the
/// text of another; they are stored one at a time, in order, afterwards. A database that turns out to be damaged is rebuilt once from the
/// library's notes, and a note that couldn't be stored for another reason is tried again with the next event.
@MainActor
internal final class NoteIndexer {
    private enum Work {
        case store(Snapshot)
        case remove(path: String)
        /// Resumes once every earlier event is applied.
        case barrier(CheckedContinuation<Void, Never>)
    }

    /// A note as its file has it.
    private struct Snapshot {
        let url: URL
        let path: String
        let document: Document
        let sharing: NoteSharing?
        let version: DiskVersion
    }

    internal let store: NoteIndexStore
    /// Called after each applied event, for lists and counts to refresh.
    internal var onChange: () -> Void = {}

    private weak var library: NotesLibrary?
    private let work: AsyncStream<Work>.Continuation
    private var task: Task<Void, Never>?
    /// The notes that couldn't be stored, by path.
    private var unstored: [String: Snapshot] = [:]
    private var hasRebuilt = false

    internal init(library: NotesLibrary, store: NoteIndexStore) {
        self.library = library
        self.store = store
        let (stream, continuation) = AsyncStream.makeStream(of: Work.self)
        self.work = continuation
        self.task = Task { [weak self] in
            for await item in stream {
                switch item {
                    case .store(let snapshot):
                        await self?.store(snapshot)
                    case .remove(let path):
                        await self?.remove(path)
                    case .barrier(let continuation):
                        continuation.resume()
                }
            }
        }
    }

    /// Queues what a library event means for the index.
    internal func handle(_ event: LibraryEvent) -> Void {
        switch event {
            case .indexed(let url), .reloaded(let url, _):
                self.queue(url)
            case .removed(let url):
                if let path = self.library?.live.fileKey(for: url)?.path {
                    self.work.yield(.remove(path: path))
                }
            case .conflict, .saveFailed, .displaced:
                break
        }
    }

    /// Queues the note as it is now. A note with unsaved edits differs from its file; its next save brings another event.
    private func queue(_ url: URL) -> Void {
        guard let live = self.library?.live, live.isDirty(url) == false, let key = live.fileKey(for: url), let file = live.workspace.files[key],
            let version = live.diskVersion(of: url)
        else {
            return
        }
        var document = file.document
        if file.idInsertion != nil {
            // This ID is only the workspace's until the note is edited; the file has none.
            document.id = nil
        }
        self.work.yield(.store(Snapshot(url: url, path: key.path, document: document, sharing: NoteSharing(source: file.tree.source), version: version)))
    }

    /// Waits until every queued event is applied. Returns at once after `shutDown()`, when nothing is queued anymore.
    internal func flush() async -> Void {
        await withCheckedContinuation { continuation in
            if case .terminated = self.work.yield(.barrier(continuation)) {
                continuation.resume()
            }
        }
    }

    /// After the library's first scan: removes the rows of notes that left the folder while the app wasn't running. Notes that
    /// couldn't be read keep theirs.
    internal func reconcile() async -> Void {
        await self.flush()
        guard let library = self.library, let stored = try? await self.store.paths() else {
            return
        }
        let present = Set(library.live.workspace.files.keys.map(\.path))
        for path in stored.subtracting(present) where library.isUnread(library.folder.appending(path: path)) == false {
            try? await self.store.remove(path: path)
        }
        self.onChange()
    }

    /// Applies the queued events, then closes the index.
    internal func shutDown() async -> Void {
        self.work.finish()
        await self.task?.value
        await self.store.close()
    }

    private func store(_ snapshot: Snapshot) async -> Void {
        let waiting = self.unstored
        self.unstored = [:]
        for snapshot in waiting.values.filter({ $0.path != snapshot.path }) + [snapshot] {
            do {
                if let dates = await NoteFiles.dates(of: snapshot.url) {
                    try await self.store.upsert(
                        NoteRecord(path: snapshot.path, document: snapshot.document, sharing: snapshot.sharing, dates: dates, diskVersion: snapshot.version.value))
                }
            }
            catch {
                await self.recover(from: error, storing: snapshot)
            }
        }
        self.onChange()
    }

    /// Rebuilds a damaged index from the library's notes, once; after that, and for any other error, the note waits for the next event.
    private func recover(from error: any Error, storing snapshot: Snapshot) async -> Void {
        self.unstored[snapshot.path] = snapshot
        if self.hasRebuilt == false, (error as? SQLiteError)?.isDamage == true, let live = self.library?.live {
            self.hasRebuilt = true
            try? await self.store.rebuild()
            for url in live.workspace.files.keys.compactMap(live.url(for:)) {
                self.queue(url)
            }
        }
    }

    private func remove(_ path: String) async -> Void {
        self.unstored[path] = nil
        try? await self.store.remove(path: path)
        self.onChange()
    }
}
