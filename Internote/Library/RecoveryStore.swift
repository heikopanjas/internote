import CryptoKit
import Foundation
import IntertextHost

/// Persists the recovery journals of notes with unsaved edits, one JSON file per note named by the SHA-256 digest of its path.
///
/// Writes and removals run in order on a serial queue, off the main actor, so a removal after a save can never be overtaken by
/// an older write.
internal final class RecoveryStore: Sendable {
    internal let directory: URL
    private let queue = DispatchQueue(label: "com.panjas.internote.recovery")

    internal init(directory: URL) {
        self.directory = directory
    }

    /// The journal file of the note at `url`.
    internal func fileURL(for url: URL) -> URL {
        let digest = SHA256.hash(data: Data(url.path(percentEncoded: false).utf8)).map { String(format: "%02x", $0) }.joined()
        return self.directory.appending(path: "\(digest).json", directoryHint: .notDirectory)
    }

    internal func write(_ journal: RecoveryJournal) -> Void {
        let file = self.fileURL(for: journal.document)
        let directory = self.directory
        // Encoding a journal of plain strings and integers cannot fail.
        if let data = try? JSONEncoder().encode(journal) {
            self.queue.async {
                try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try? data.write(to: file, options: .atomic)
            }
        }
    }

    internal func remove(for url: URL) -> Void {
        let file = self.fileURL(for: url)
        self.queue.async {
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Every journal that decodes, after all earlier writes and removals.
    internal func journals() async -> [RecoveryJournal] {
        let directory = self.directory
        return await withCheckedContinuation { continuation in
            self.queue.async {
                let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
                let journals = files.filter { $0.pathExtension == "json" }.compactMap { file in
                    return (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(RecoveryJournal.self, from: $0) }
                }
                continuation.resume(returning: journals)
            }
        }
    }
}
