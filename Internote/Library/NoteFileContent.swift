import Foundation
import IntertextHost

/// A note file's text as read from disk, with the disk version it was read at.
internal struct NoteFileContent: Sendable, Equatable {
    internal let url: URL
    internal let text: String
    internal let version: DiskVersion
    /// The dates of the file when it was read; nil for a text the app wrote itself.
    internal var dates: NoteFileDates?
}
