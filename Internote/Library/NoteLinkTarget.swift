import Foundation

/// What a link in a note leads to.
internal enum NoteLinkTarget: Equatable {
    /// A note, and for a link into it the place in its source, as a UTF-8 offset.
    case note(URL, place: Int?)
    /// A note that doesn't have the heading or name the link asks for.
    case partMissing(URL, String)
    /// No note of the folder.
    case missing
    /// Several notes or headings have the ID.
    case ambiguous
    /// Anything another app opens, such as a web address.
    case external(URL)
}
