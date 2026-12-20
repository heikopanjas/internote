import Foundation

/// Where the notes folder stands at launch.
internal enum NotesFolderState: Equatable, Sendable {
    /// The user has not chosen a folder yet.
    case notChosen
    /// A folder was chosen, but its bookmark no longer resolves.
    case missing
    case chosen(URL)
}
