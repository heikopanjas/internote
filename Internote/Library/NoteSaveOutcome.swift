import Foundation

/// What became of saving one note.
internal enum NoteSaveOutcome: Sendable, Equatable {
    /// The text the save started with is in the note's file, or there was nothing to save.
    case saved
    /// The file changed under the unsaved edits and was left alone.
    case conflict(Unsaved)
    /// The file couldn't be written, with the system's reason.
    case failed(String, Unsaved)

    /// Where the unsaved text is.
    internal enum Unsaved: Sendable, Equatable {
        /// On disk, as a recovery record; the next start of the library brings it back.
        case kept
        /// Only in memory.
        case atRisk
    }

    /// Whether the user must know before the note is given up. A kept conflict comes back by itself.
    internal var needsDecision: Bool {
        return self != .saved && self != .conflict(.kept)
    }

    /// Whether the unsaved text is lost with the app.
    internal var isAtRisk: Bool {
        switch self {
            case .saved:
                return false
            case .conflict(let unsaved), .failed(_, let unsaved):
                return unsaved == .atRisk
        }
    }

    /// The system's reason for a failed save.
    internal var reason: String? {
        guard case .failed(let reason, _) = self else {
            return nil
        }
        return reason
    }

    /// Throws unless the note is saved.
    internal func check(_ url: URL) throws(LibraryError) -> Void {
        switch self {
            case .saved:
                return
            case .conflict:
                throw .noteChanged(url)
            case .failed(let reason, _):
                throw .writeFailed(reason)
        }
    }
}
