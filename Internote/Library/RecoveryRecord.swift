import Foundation
import IntertextHost

/// The unsaved text of one note, kept on disk until the note is saved.
///
/// It holds the complete text instead of a list of edits, so the text can be restored whatever became of the file meanwhile. The
/// digest tells whether the file is still the one the edits started from.
internal struct RecoveryRecord: Sendable, Equatable, Codable {
    internal let document: URL
    /// The SHA-256 digest of the file's text the edits started from; nil when the note has no file.
    internal let baseDigest: String?
    internal let text: String

    internal init(document: URL, baseDigest: String?, text: String) {
        self.document = document
        self.baseDigest = baseDigest
        self.text = text
    }

    /// The unsaved `text` of the note whose edits `journal` lists.
    internal init(_ journal: RecoveryJournal, text: String) {
        self.init(document: journal.document, baseDigest: journal.baseText == nil ? journal.baseDigest : nil, text: text)
    }

    /// Whether the edits started from `text`, so they can be saved over it.
    internal func startsFrom(_ text: String) -> Bool {
        return RecoveryJournal.digest(of: text) == self.baseDigest
    }
}
