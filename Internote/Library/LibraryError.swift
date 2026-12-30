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
    /// A heading's `:ID:` can't be used for a link: it isn't one, there are several, or something else has it too.
    case unusableID
    /// The library is about to be given up, with the app or for another folder, and takes no more changes.
    case closed

    /// The system's reason, for errors the user has to know about. After the others the lists only need to catch up.
    internal var reason: String? {
        switch self {
            case .unknownNote, .noteChanged, .closed:
                return nil
            case .unusableID:
                return String(localized: "The heading has an ID that doesn't work for links, or that is used twice. Show the source (⌘.) to correct it.")
            case .unreadable(let reason), .writeFailed(let reason):
                return reason
        }
    }
}
