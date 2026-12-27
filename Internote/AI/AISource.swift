import Foundation

/// Something the user attaches to a message.
internal enum AISource: Hashable, Sendable {
    /// What is selected in a note.
    case selection(String, in: URL)
    case note(URL)
    /// Every note with this context or tag.
    case mention(Mention)
}
