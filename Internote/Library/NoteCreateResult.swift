import IntertextHost

/// The outcome of creating a new note file.
internal enum NoteCreateResult: Sendable, Equatable {
    case created(DiskVersion)
    /// A file with that name already exists; it was left alone.
    case exists
    case failed(String)
}
