import Foundation
import IntertextHost

/// The outcome of writing a note's text to disk.
internal indirect enum NoteWriteResult: Sendable, Equatable {
    /// The text is on disk, at this version.
    case saved(DiskVersion)
    /// The file changed on disk since the expected version, so nothing was written.
    case changed(NoteFileContent)
    /// The file was removed from disk since the expected version, so nothing was written.
    case removed
    /// The write failed, with the system's reason.
    case failed(String)
    /// Another app wrote at the same moment, more than once, or its version couldn't go back. That one is only in the file `kept` now; the
    /// other result says what is in the note's place.
    case interrupted(NoteWriteResult, kept: URL)
}
