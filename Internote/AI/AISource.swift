import Foundation

/// Something the user attaches to a message.
internal enum AISource: Hashable, Sendable {
    /// What is selected in a note, and the end of the note's source as it was then, from what shows on: the selection goes along only while the
    /// note still ends that way.
    case selection(String, of: String, in: URL)
    case note(URL)
    /// Every note with this context or tag.
    case mention(Mention)
}
