import Foundation

/// A note file's creation and modification dates.
internal struct NoteFileDates: Equatable, Sendable {
    internal let created: Date
    internal let modified: Date
}
