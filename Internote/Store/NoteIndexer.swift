import Foundation
import IntertextHost

/// Keeps the note index in step with the library: every indexed note becomes a row, every removed note leaves.
///
/// Events are applied one at a time, in order, off the event callback; each read of the library happens when its event is
/// applied, so a note changed twice is stored as it is now.
@MainActor
internal final class NoteIndexer {
    private enum Work {
        case event(LibraryEvent)
        /// Resumes once every earlier event is applied.
        case barrier(CheckedContinuation<Void, Never>)
    }

    internal let store: NoteIndexStore
    /// Called after each applied event, for lists and counts to refresh.
    internal var onChange: () -> Void = {}

    private weak var library: NotesLibrary?
    private let work: AsyncStream<Work>.Continuation
    private var task: Task<Void, Never>?

    internal init(library: NotesLibrary, store: NoteIndexStore) {
        self.library = library
        self.store = store
        let (stream, continuation) = AsyncStream.makeStream(of: Work.self)
        self.work = continuation
        self.task = Task { [weak self] in
            for await item in stream {
                switch item {
                    case .event(let event):
                        await self?.apply(event)
                    case .barrier(let continuation):
                        continuation.resume()
                }
            }
        }
    }

    /// Queues a library event.
    internal func handle(_ event: LibraryEvent) -> Void {
        self.work.yield(.event(event))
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

    private func apply(_ event: LibraryEvent) async -> Void {
        switch event {
            case .indexed(let url), .reloaded(let url, _):
                await self.index(url)
            case .removed(let url):
                if let path = self.library?.live.fileKey(for: url)?.path {
                    try? await self.store.remove(path: path)
                }
            case .conflict, .saveFailed:
                return
        }
        self.onChange()
    }

    private func index(_ url: URL) async -> Void {
        guard let live = self.library?.live, let key = live.fileKey(for: url), let file = live.workspace.files[key],
            let version = live.diskVersion(of: url), let dates = await NoteFiles.dates(of: url)
        else {
            return
        }
        _ = try? await self.store.upsert(NoteRecord(path: key.path, document: file.document, dates: dates, diskVersion: version.value))
    }
}
