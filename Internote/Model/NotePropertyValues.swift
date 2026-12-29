import Foundation

/// The properties of a note that take a moment: its file's dates and the length of its text.
internal struct NotePropertyValues: Equatable, Sendable {
    /// What the note itself says, else the file's date; nil without either.
    internal let created: Date?
    internal let modified: Date?
    internal let size: TextLength

    @concurrent
    internal static func load(for properties: NoteProperties) async -> NotePropertyValues {
        var dates: NoteFileDates?
        if let file = properties.file {
            dates = await NoteFiles.dates(of: file.url)
        }
        return NotePropertyValues(created: properties.created ?? dates?.created, modified: dates?.modified, size: TextLength(of: properties.text))
    }
}
