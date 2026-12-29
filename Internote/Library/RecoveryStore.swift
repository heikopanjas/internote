import CryptoKit
import Foundation
import IntertextHost

/// Persists the unsaved text of notes, one JSON file per note named by the SHA-256 digest of its path.
///
/// Writes and removals run in order on a serial queue, off the main actor, so a removal after a save can never be overtaken by
/// an older write.
internal final class RecoveryStore: Sendable {
    internal let directory: URL
    private let queue = DispatchQueue(label: "com.panjas.internote.recovery")

    internal init(directory: URL) {
        self.directory = directory
    }

    /// The record's file for the note at `url`.
    internal func fileURL(for url: URL) -> URL {
        let digest = SHA256.hash(data: Data(url.path(percentEncoded: false).utf8)).map { String(format: "%02x", $0) }.joined()
        return self.directory.appending(path: "\(digest).json", directoryHint: .notDirectory)
    }

    /// Writes the record, then calls `completion` with whether it is on disk.
    internal func write(_ record: RecoveryRecord, completion: @escaping @Sendable (Bool) -> Void = { _ in }) -> Void {
        let file = self.fileURL(for: record.document)
        let directory = self.directory
        self.queue.async {
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try JSONEncoder().encode(record).write(to: file, options: .atomic)
                completion(true)
            }
            catch {
                completion(false)
            }
        }
    }

    internal func remove(for url: URL) -> Void {
        let file = self.fileURL(for: url)
        self.queue.async {
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Waits for every earlier write and removal.
    internal func finish() async -> Void {
        await withCheckedContinuation { continuation in
            self.queue.async {
                continuation.resume()
            }
        }
    }

    /// Where files go that hold no text to restore, so they aren't tried again at every start.
    internal var unreadableDirectory: URL {
        return self.directory.appending(path: "Unreadable", directoryHint: .isDirectory)
    }

    /// Where versions of notes go that another app wrote and that have no place anymore. Nothing deletes them but the user.
    internal var displacedDirectory: URL {
        return self.directory.appending(path: "Displaced", directoryHint: .isDirectory)
    }

    /// Every record, after all earlier writes and removals. Files that can't be read as one are moved to ``unreadableDirectory``.
    internal func records() async -> [RecoveryRecord] {
        let directory = self.directory
        let unreadable = self.unreadableDirectory
        return await withCheckedContinuation { continuation in
            self.queue.async {
                let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
                var records: [RecoveryRecord] = []
                for file in files where file.pathExtension == "json" {
                    if let record = Self.record(in: file) {
                        records.append(record)
                    }
                    else {
                        try? FileManager.default.createDirectory(at: unreadable, withIntermediateDirectories: true)
                        try? FileManager.default.moveItem(at: file, to: unreadable.appending(path: "\(UUID().uuidString)-\(file.lastPathComponent)"))
                    }
                }
                continuation.resume(returning: records)
            }
        }
    }

    /// The record in `file`. Up to 0.11 these files held Intertext's journal, whose edits restore a text only on the one they started
    /// from.
    private static func record(in file: URL) -> RecoveryRecord? {
        guard let data = try? Data(contentsOf: file) else {
            return nil
        }
        if let record = try? JSONDecoder().decode(RecoveryRecord.self, from: data) {
            return record
        }
        let journal = try? JSONDecoder().decode(RecoveryJournal.self, from: data)
        let base = journal.flatMap { try? String(contentsOf: $0.document, encoding: .utf8) } ?? ""
        return journal.flatMap { journal in journal.recoveredText(from: base).map { RecoveryRecord(journal, text: $0) } }
    }
}
