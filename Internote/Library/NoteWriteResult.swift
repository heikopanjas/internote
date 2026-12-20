import IntertextHost

/// The outcome of writing a note's text to disk.
internal enum NoteWriteResult: Sendable, Equatable {
    /// The text is on disk, at this version.
    case saved(DiskVersion)
    /// The file changed on disk since the expected version, so nothing was written.
    case changed(NoteFileContent)
    /// The file was removed from disk since the expected version, so nothing was written.
    case removed
    /// The write failed, with the system's reason.
    case failed(String)
}
