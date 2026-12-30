import Foundation
import IntertextHost

/// A note file's text as read from disk, with the disk version it was read at.
internal struct NoteFileContent: Sendable, Equatable {
    internal let url: URL
    /// Without the byte order mark that some editors put at the start: it says how the file is written, and is no part of the text.
    internal let text: String
    internal let version: DiskVersion
    /// The dates of the file when it was read; nil for a text the app wrote itself.
    internal var dates: NoteFileDates?
    /// Whether the file starts with a byte order mark, which it keeps when the note is saved.
    internal var isMarked = false
}
