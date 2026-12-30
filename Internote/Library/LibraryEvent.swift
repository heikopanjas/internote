import Foundation
import IntertextEditor

/// What changed in the notes library, for the index and the open editors.
internal enum LibraryEvent: Sendable, Equatable {
    /// A note was read from disk, or saved by the app, and indexed.
    case indexed(URL)
    /// The file of a note has other dates than before and the same text, as after a sync or a restored backup.
    case touched(URL)
    /// A closed note left the folder and the index.
    case removed(URL)
    /// An open note without unsaved edits now shows the text from disk, through these changes.
    case reloaded(URL, [DocumentChange])
    /// An open note was changed by something else than its text, such as a checkbox or the sidebar. Its text follows before the change is saved.
    case edited(URL)
    /// An open note with unsaved edits changed on disk, or changed back; `live.conflict(in:)` says which. Resolve a conflict with
    /// `NotesLibrary.resolveConflict(in:keepingEdits:)`.
    case conflict(URL)
    /// An open note couldn't be saved, or can be again; `NotesLibrary.saveFailures` says which.
    case saveFailed(URL)
    /// Another app wrote the note with this title while the app saved it, and one of its versions is only in the file `copy` now.
    case displaced(URL, title: String, copy: URL)

    /// The note the event is about.
    internal var url: URL {
        switch self {
            case .indexed(let url), .touched(let url), .removed(let url), .reloaded(let url, _), .edited(let url), .conflict(let url), .saveFailed(let url), .displaced(let url, _, _):
                return url
        }
    }
}
