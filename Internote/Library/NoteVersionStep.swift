import IntertextHost
import IntertextText

/// How the app itself brought a note's file from one version to the next.
internal struct NoteVersionStep: Sendable {
    internal let from: DiskVersion?
    internal let to: DiskVersion
    /// The edits in order, each a set of replacements in the text before it.
    internal let edits: [[TextReplacement]]
}
