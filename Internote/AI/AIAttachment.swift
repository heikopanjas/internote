import Foundation

/// A note, or a part of one, that goes along with a message.
internal struct AIAttachment: Equatable, Sendable {
    internal let title: String
    /// Its org source without the file's header.
    internal let text: String
    internal var contexts: [String] = []
    internal var tags: [String] = []
    internal var modified: Date?
    /// Whether it is only what was selected in the note.
    internal var isExcerpt = false

    /// How a model gets it: the text in a tag that says which note it is. Questions such as what changed last need the date.
    internal var source: String {
        var attributes = [("title", self.title)]
        attributes += self.contexts.isEmpty == true ? [] : [("contexts", self.contexts.joined(separator: ", "))]
        attributes += self.tags.isEmpty == true ? [] : [("tags", self.tags.joined(separator: ", "))]
        attributes += self.modified.map { [("modified", $0.formatted(Self.dateStyle))] } ?? []
        attributes += self.isExcerpt == true ? [("excerpt", "yes")] : []
        let written = attributes.map { name, value in
            return " \(name)=\"\(value.replacing("\"", with: "'").replacing(/\s+/, with: " "))\""
        }
        return "<note\(written.joined())>\n\(self.text)\n</note>"
    }

    private static let dateStyle = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
}
