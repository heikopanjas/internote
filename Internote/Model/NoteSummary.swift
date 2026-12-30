import Foundation
import IntertextHost

/// One row of the note list.
internal struct NoteSummary: Equatable, Sendable {
    /// Marks where a search match starts and ends in `excerpt`.
    internal static let matchStart = "\u{2}"
    internal static let matchEnd = "\u{3}"

    internal let path: String
    internal let title: String
    internal let contexts: [String]
    internal let tags: [String]
    internal let modified: Date
    /// What the note says about its sharing, when it was indexed.
    internal let sharing: NoteSharing?
    /// The version of the file the row is about.
    internal let version: DiskVersion
    /// The search snippet with its matches marked, or the first line of the body.
    internal var excerpt: String
}
