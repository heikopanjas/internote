import CoreServices
import Foundation

/// Watches a folder tree with FSEvents at file level and delivers the changed paths in batches, in order.
///
/// Without a stream, or one that doesn't start, nothing is delivered and `isRunning` is false.
///
/// The stream's callback runs on a private serial queue; `stop()` invalidates the stream on that queue, so no callback runs
/// after it. The class is `@unchecked Sendable` because the FSEvents stream reference is a C pointer that only that queue uses.
internal final class FileWatcher: @unchecked Sendable {
    /// One changed path. `needsRescan` is set for folders and when FSEvents dropped events, so the whole tree must be read again.
    internal struct Event: Sendable, Equatable {
        internal let url: URL
        internal let needsRescan: Bool
    }

    internal let events: AsyncStream<[Event]>
    private let continuation: AsyncStream<[Event]>.Continuation
    private let queue = DispatchQueue(label: "com.panjas.internote.file-watcher")
    private var stream: FSEventStreamRef?
    /// Whether changes are delivered. Set only in `init`, so it can be read from anywhere.
    internal private(set) var isRunning = false

    private static let rescanFlags = FSEventStreamEventFlags(
        kFSEventStreamEventFlagItemIsDir | kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagRootChanged)

    /// Starts watching `folder`. `latency` is how long FSEvents collects changes before it delivers them, in seconds. `start` starts the
    /// stream and returns whether that worked.
    internal init(folder: URL, latency: TimeInterval, start: (FSEventStreamRef) -> Bool = FSEventStreamStart) {
        (self.events, self.continuation) = AsyncStream.makeStream(of: [Event].self)
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes)
        self.stream = FSEventStreamCreate(
            nil, Self.callback, &context, [folder.path(percentEncoded: false)] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            latency, flags)
        if let stream = self.stream {
            FSEventStreamSetDispatchQueue(stream, self.queue)
            self.isRunning = start(stream)
        }
    }

    deinit {
        self.stop()
    }

    /// Stops watching and ends `events`. Safe to call more than once.
    internal func stop() -> Void {
        self.queue.sync {
            if let stream = self.stream {
                if self.isRunning == true {
                    FSEventStreamStop(stream)
                }
                FSEventStreamInvalidate(stream)
                FSEventStreamRelease(stream)
            }
            self.stream = nil
        }
        self.continuation.finish()
    }

    private func deliver(paths: [String], flags: UnsafePointer<FSEventStreamEventFlags>) -> Void {
        var batch: [Event] = []
        for (index, path) in paths.enumerated() {
            let needsRescan = flags[index] & Self.rescanFlags != 0
            batch.append(Event(url: URL(filePath: path, directoryHint: needsRescan ? .isDirectory : .notDirectory), needsRescan: needsRescan))
        }
        self.continuation.yield(batch)
    }

    private static let callback: FSEventStreamCallback = { _, info, _, paths, flags, _ in
        if let info = info, let paths = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] {
            Unmanaged<FileWatcher>.fromOpaque(info).takeUnretainedValue().deliver(paths: paths, flags: flags)
        }
    }
}
