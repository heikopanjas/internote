/// What reading a note's file found. A file that can't be read is not a file that is gone: only the latter removes a note.
internal enum NoteFileState: Sendable, Equatable {
    case content(NoteFileContent)
    /// There is no such file.
    case missing
    /// The file can't be read now, or isn't UTF-8, with the reason.
    case unreadable(String)

    internal var content: NoteFileContent? {
        guard case .content(let content) = self else {
            return nil
        }
        return content
    }
}
