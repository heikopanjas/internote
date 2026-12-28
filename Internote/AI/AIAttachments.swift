/// Everything that goes along with a message, as the user sees it before sending.
internal struct AIAttachments: Equatable, Sendable {
    internal var notes: [AIAttachment] = []
    /// The titles of notes that were attached but don't go along: there was no room for them, or they couldn't be read.
    internal var leftOut: [String] = []
    /// The titles of private notes that were attached. They never go along.
    internal var withheld: [String] = []

    internal var characterCount: Int {
        return self.notes.reduce(0) { $0 + $1.text.count }
    }
}
