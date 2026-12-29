import Foundation

/// Keeps the draft of the New Note panel in a file, so it is still there after quitting and after a crash.
///
/// While the draft changes it is written at most once per interval, like the recovery records of notes. An empty draft, as after a save, has no file.
@MainActor
internal final class DraftKeeper {
    /// The draft as it is now.
    internal var draft: () -> CaptureDraft = { CaptureDraft() }

    private let file: URL
    private let interval: Duration
    private var waiting: Task<Void, Never>?
    /// Writes one after the other, so an older draft never replaces a newer one.
    private var writing: Task<Bool, Never>?

    internal init(file: URL, interval: Duration) {
        self.file = file
        self.interval = interval
    }

    /// What an earlier session left; nil without anything.
    internal func kept() -> CaptureDraft? {
        let record = (try? Data(contentsOf: self.file)).flatMap { try? JSONDecoder().decode(DraftRecord.self, from: $0) }
        return record?.draft
    }

    /// Writes the draft after the interval, with every change until then.
    internal func changed() -> Void {
        guard self.waiting == nil else {
            return
        }
        let interval = self.interval
        self.waiting = Task { [weak self] in
            try? await Task.sleep(for: interval)
            if Task.isCancelled == false {
                _ = await self?.keep()
            }
        }
    }

    /// Writes the draft now. Returns whether the file says what the draft does.
    @discardableResult
    internal func keep() async -> Bool {
        self.waiting?.cancel()
        self.waiting = nil
        let draft = self.draft()
        let file = self.file
        let earlier = self.writing
        let task = Task {
            _ = await earlier?.value
            return await Self.write(draft, to: file)
        }
        self.writing = task
        return await task.value
    }

    @concurrent
    private static func write(_ draft: CaptureDraft, to file: URL) async -> Bool {
        do {
            if draft.isEmpty == false || draft.mentions.isEmpty == false {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(DraftRecord(draft)).write(to: file, options: .atomic)
            }
            else if FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) == true {
                try FileManager.default.removeItem(at: file)
            }
            return true
        }
        catch {
            return false
        }
    }
}
