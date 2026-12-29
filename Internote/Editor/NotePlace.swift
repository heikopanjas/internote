import Foundation

/// A note and where the user was in it, to come back to.
internal struct NotePlace: Identifiable {
    /// The note.
    internal let id: URL
    /// The caret in the note's text, without its header.
    internal var caret = 0
    /// The first line on the screen; nil at the top.
    internal var scroll: ScrollPlace?
    internal var folds = Folds()
}
