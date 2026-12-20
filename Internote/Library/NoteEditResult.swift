/// The outcome of applying an edit to a closed note on disk.
internal enum NoteEditResult: Sendable, Equatable {
    /// The edit is on disk; the note's new text and version.
    case applied(NoteFileContent)
    /// The file isn't at the version the edit was computed from: its current content, or nil when it is gone.
    case stale(NoteFileContent?)
    case failed(String)
}
