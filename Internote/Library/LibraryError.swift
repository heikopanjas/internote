import Foundation

/// Why the library couldn't carry out a request on a note.
internal enum LibraryError: Error, Equatable, Sendable {
    /// The library has no note at this URL.
    case unknownNote(URL)
    /// The note changed on disk since the index read it; the index has caught up, so try again.
    case noteChanged(URL)
    /// The note's file is there but can't be read, with the reason.
    case unreadable(String)
    /// The note couldn't be written, with the system's reason.
    case writeFailed(String)
}
