import Foundation

/// A note and where the user was in it, to come back to, or where a link in it leads.
internal struct NotePlace: Identifiable, Equatable {
    /// The note.
    internal let id: URL
    /// The caret in the note's text, without its header.
    internal var caret = 0
    /// The first line on the screen; nil at the top.
    internal var scroll: ScrollPlace?
    internal var folds = Folds()
    /// Where a link leads, as a UTF-8 offset in the source, instead of all the others.
    internal var target: Int?
}
