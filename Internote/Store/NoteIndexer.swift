import Foundation
import IntertextCore
import IntertextHost
import IntertextWorkspace

/// Keeps the note index in step with the library: every indexed note becomes a row, every removed note leaves.
///
/// The parsed note and the version of its file are taken together when the event arrives, so a row never mixes one version with the
/// text of another; they are stored one at a time, in order, afterwards. A database that turns out to be damaged, whoever read or wrote it, is
/// rebuilt once from the library's notes. What couldn't be stored or removed for another reason waits, and is tried again with the next event and
/// after a while.
@MainActor
internal final class NoteIndexer {
    private enum Work {
        case store(Snapshot)
        case remove(path: String)
        /// Removes the rows of notes that are gone, and resumes.
        case reconcile(CheckedContinuation<Void, Never>)
        /// Tries again what failed.
        case retry
        /// Resumes once every earlier event is applied.
        case barrier(CheckedContinuation<Void, Never>)
    }

    /// A note as its file has it.
    private struct Snapshot {
        let url: URL
        let path: String
        let document: Document
        let source: String
        let version: DiskVersion
    }

    /// The longest wait before another try.
    private static let longestDelay = Duration.seconds(60)

    internal let store: NoteIndexStore
    /// Called when the index changed, for lists and counts to refresh.
    internal var onChange: () -> Void = {}

    private weak var library: NotesLibrary?
    private let work: AsyncStream<Work>.Continuation
    private var task: Task<Void, Never>?
    /// The notes that couldn't be stored, by path.
    private var unstored: [String: Snapshot] = [:]
    /// The paths of notes that are gone and whose rows couldn't be removed.
    private var unremoved: Set<String> = []
    /// Whether the rows of notes that are gone couldn't be looked for.
    private var isUnreconciled = false
    private var hasRebuilt = false
    /// Waits before what failed is tried again.
    private var retryTask: Task<Void, Never>?
    /// Whether the database was locked at the last try. Each try waits for the lock, so events only add to what is waiting then.
    private var isLocked = false
    private let retryDelay: Duration
    private var nextDelay: Duration

    internal init(library: NotesLibrary, store: NoteIndexStore, retryDelay: Duration = .seconds(3)) {
        self.library = library
        self.store = store
        self.retryDelay = retryDelay
        self.nextDelay = retryDelay
        let (stream, continuation) = AsyncStream.makeStream(of: Work.self)
        self.work = continuation
        self.task = Task { [weak self] in
            await store.setDamageHandler {
                continuation.yield(.retry)
            }
            for await item in stream {
                switch item {
                    case .store(let snapshot):
                        self?.unremoved.remove(snapshot.path)
                        self?.unstored[snapshot.path] = snapshot
                        await self?.settle()
                    case .remove(let path):
                        self?.unstored[path] = nil
                        self?.unremoved.insert(path)
                        await self?.settle()
                    case .reconcile(let continuation):
                        self?.isUnreconciled = true
                        await self?.settle()
                        continuation.resume()
                    case .retry:
                        self?.isLocked = false
                        await self?.settle()
                    case .barrier(let continuation):
                        continuation.resume()
                }
            }
        }
    }

    /// Queues what a library event means for the index.
    internal func handle(_ event: LibraryEvent) -> Void {
        switch event {
            case .indexed(let url), .touched(let url), .reloaded(let url, _):
                self.queue(url)
            case .removed(let url):
                if let path = self.library?.live.fileKey(for: url)?.path {
                    self.work.yield(.remove(path: path))
                }
            case .edited, .conflict, .saveFailed, .displaced:
                break
        }
    }

    /// Queues the note as it is now. A note with unsaved edits differs from its file; its next save brings another event.
    private func queue(_ url: URL) -> Void {
        if let snapshot = self.snapshot(of: url) {
            self.work.yield(.store(snapshot))
        }
    }

    private func snapshot(of url: URL) -> Snapshot? {
        // The parsed note follows the text only when it is asked to, and edits that were taken back are still in it until then.
        self.library?.indexEdits()
        guard let live = self.library?.live, live.isDirty(url) == false, let key = live.fileKey(for: url), let file = live.workspace.files[key],
            let version = live.diskVersion(of: url)
        else {
            return nil
        }
        var document = file.document
        if file.idInsertion != nil {
            // This ID is only the workspace's until the note is edited; the file has none.
            document.id = nil
        }
        return Snapshot(url: url, path: key.path, document: document, source: file.tree.source, version: version)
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
        await withCheckedContinuation { continuation in
            if case .terminated = self.work.yield(.reconcile(continuation)) {
                continuation.resume()
            }
        }
    }

    /// Applies the queued events, then closes the index.
    internal func shutDown() async -> Void {
        self.retryTask?.cancel()
        self.work.finish()
        await self.task?.value
        await self.store.close()
    }

    // MARK: - Applying

    /// What became of a try to bring the index up to date.
    private struct Attempt {
        var hasChanged = false
        var hasFailed = false
        var isLocked = false

        mutating func failed(_ error: any Error) -> Void {
            self.hasFailed = true
            self.isLocked = (error as? SQLiteError)?.isBusy == true
        }
    }

    /// Applies everything that waits: usually the one event that just came, and what failed before.
    private func settle() async -> Void {
        guard self.isLocked == false else {
            return
        }
        var attempt = Attempt()
        await self.removeGone(&attempt)
        await self.storeWaiting(&attempt)
        if await self.store.isDamaged == true {
            await self.rebuild(&attempt)
        }
        self.isLocked = attempt.isLocked
        if attempt.hasChanged == true {
            self.onChange()
        }
        if attempt.hasFailed == true {
            self.retryLater()
        }
        else {
            self.nextDelay = self.retryDelay
        }
    }

    private func removeGone(_ attempt: inout Attempt) async -> Void {
        if self.isUnreconciled == true, let library = self.library {
            do {
                let present = Set(library.live.workspace.files.keys.map(\.path))
                self.unremoved.formUnion(try await self.store.paths().subtracting(present).filter { library.isUnread(library.folder.appending(path: $0)) == false })
                self.isUnreconciled = false
            }
            catch {
                attempt.failed(error)
            }
        }
        for path in self.unremoved where attempt.isLocked == false {
            do {
                // Another note may have the path by now. Its own event brings the row up to date.
                if self.isThere(path) == false, try await self.store.remove(path: path) == true {
                    attempt.hasChanged = true
                }
                self.unremoved.remove(path)
            }
            catch {
                attempt.failed(error)
            }
        }
    }

    private func isThere(_ path: String) -> Bool {
        return self.library.map { library in library.live.fileKey(for: library.folder.appending(path: path)).flatMap { library.live.workspace.files[$0] } != nil } == true
    }

    private func storeWaiting(_ attempt: inout Attempt) async -> Void {
        for snapshot in self.unstored.values where attempt.isLocked == false {
            do {
                if let dates = await NoteFiles.dates(of: snapshot.url) {
                    let record = NoteRecord(path: snapshot.path, document: snapshot.document, source: snapshot.source, dates: dates, diskVersion: snapshot.version.value)
                    let isNew = try await self.store.upsert(record)
                    attempt.hasChanged = attempt.hasChanged || isNew
                }
                self.unstored[snapshot.path] = nil
            }
            catch {
                attempt.failed(error)
            }
        }
    }

    /// Starts a damaged index over with all the library's notes, once. Lists hear of it only when it is complete, so they keep what they show.
    private func rebuild(_ attempt: inout Attempt) async -> Void {
        guard self.hasRebuilt == false, let live = self.library?.live else {
            return
        }
        do {
            try await self.store.rebuild()
        }
        catch {
            attempt.failed(error)
            return
        }
        self.hasRebuilt = true
        self.unremoved = []
        self.unstored = [:]
        for snapshot in live.workspace.files.keys.compactMap(live.url(for:)).compactMap(self.snapshot(of:)) {
            self.unstored[snapshot.path] = snapshot
        }
        attempt = Attempt(hasChanged: true)
        await self.storeWaiting(&attempt)
    }

    /// Tries again after a while, and after longer and longer ones as long as it doesn't help.
    private func retryLater() -> Void {
        guard self.retryTask == nil else {
            return
        }
        let delay = self.nextDelay
        self.nextDelay = min(delay * 2, Self.longestDelay)
        self.retryTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            self?.retryTask = nil
            self?.work.yield(.retry)
        }
    }
}
