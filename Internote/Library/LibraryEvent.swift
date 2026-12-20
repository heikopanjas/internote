import Foundation
import IntertextEditor

/// What changed in the notes library, for the index and the open editors.
internal enum LibraryEvent: Sendable, Equatable {
    /// A closed note was read from disk and indexed.
    case indexed(URL)
    /// A closed note left the folder and the index.
    case removed(URL)
    /// An open note without unsaved edits now shows the text from disk, through these changes.
    case reloaded(URL, [DocumentChange])
    /// An open note with unsaved edits changed on disk; resolve it with `NotesLibrary.resolveConflict(in:keepingEdits:)`.
    case conflict(URL)
}
