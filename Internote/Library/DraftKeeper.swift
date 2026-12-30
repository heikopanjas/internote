import Foundation

/// Keeps the draft of the New Note panel in a file, so it is still there after quitting and after a crash.
///
/// While the draft changes it is written at most once per interval, like the recovery records of notes. An empty draft, as after a save, has no file.
/// A file that can't be read is never written over or deleted: it is moved aside, and the user is told.
@MainActor
internal final class DraftKeeper {
    /// The draft as it is now.
    internal var draft: () -> CaptureDraft = { CaptureDraft() }
    /// Where the file of an earlier draft is that couldn't be read; nil without one.
    internal private(set) var unreadable: URL?

    private let file: URL
    /// Where a file goes that can't be read.
    private let directory: URL
    private let interval: Duration
    private var waiting: Task<Void, Never>?
    /// Writes one after the other, so an older draft never replaces a newer one.
    private var writing: Task<Bool, Never>?
    /// A draft that is made into a note, and the note's ID.
    private var saving: (draft: CaptureDraft, note: String)?

    internal init(file: URL, keepingIn directory: URL, interval: Duration) {
        self.file = file
        self.directory = directory
        self.interval = interval
    }

    // MARK: - Reading

    /// What an earlier session left; nil without anything, and when it can't be read.
    internal func restore() -> CaptureDraft? {
        guard FileManager.default.fileExists(atPath: self.file.path(percentEncoded: false)) == true else {
            return nil
        }
        guard let record = (try? Data(contentsOf: self.file)).flatMap({ try? JSONDecoder().decode(DraftRecord.self, from: $0) }) else {
            self.setAside()
            return nil
        }
        self.saving = record.note.map { (record.draft, $0) }
        return record.draft
    }

    /// Whether the draft is the one that became a note just before the app went away. `isKnown` says whether a note has an ID.
    internal func isSaved(isKnown: (String) -> Bool) -> Bool {
        return self.saving.map { $0.draft == self.draft() && isKnown($0.note) } ?? false
    }

    /// Moves the file away, so the next draft has a place. When that isn't possible, it stays, and nothing else is written there.
    private func setAside() -> Void {
        let copy = self.directory.appending(path: "Draft-\(UUID().uuidString.prefix(8)).json", directoryHint: .notDirectory)
        do {
            try FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: self.file, to: copy)
            self.unreadable = copy
        }
        catch {
            self.unreadable = self.file
        }
    }

    // MARK: - Writing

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

    /// Writes which note the draft becomes, before that note is made. If the app goes away before the draft's file is gone, the next start knows
    /// from the note that the draft is saved.
    internal func startSaving(_ draft: CaptureDraft, as note: String) async -> Void {
        self.saving = (draft, note)
        await self.keep()
    }

    /// Writes what the panel holds after a save: nothing, a draft that couldn't be saved, or a new one.
    internal func finishSaving() async -> Void {
        self.saving = nil
        await self.keep()
    }

    /// Writes the draft now. Returns whether the file says what the draft does.
    @discardableResult
    internal func keep() async -> Bool {
        self.waiting?.cancel()
        self.waiting = nil
        let draft = self.draft()
        let isEmpty = draft.isEmpty == true && draft.mentions.isEmpty == true
        if self.unreadable == self.file {
            self.setAside()
            if self.unreadable == self.file {
                return isEmpty
            }
        }
        let record = isEmpty == true ? nil : DraftRecord(draft, note: self.saving.flatMap { $0.draft == draft ? $0.note : nil })
        let file = self.file
        let earlier = self.writing
        let task = Task {
            _ = await earlier?.value
            return await Self.write(record, to: file)
        }
        self.writing = task
        return await task.value
    }

    /// Writes the record, or removes the file without one.
    @concurrent
    private static func write(_ record: DraftRecord?, to file: URL) async -> Bool {
        do {
            if let record = record {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(record).write(to: file, options: .atomic)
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
