import Foundation

/// What the capture panel holds: the title, the text, and the contexts and tags typed in them, which left them.
internal struct CaptureDraft: Equatable, Sendable {
    internal let title: String
    internal let body: String
    internal let mentions: [Mention]
    /// The sharing of the new note; nil when it shouldn't have one of its own.
    internal let sharing: NoteSharing?

    /// Line and paragraph separators, which a text view inserts for Shift-Return, become newlines: org files break lines
    /// only with newlines. No-break spaces in list markup become spaces, so checkboxes typed with Option held count.
    internal init(title: String = "", text: String = "", mentions: [Mention] = [], sharing: NoteSharing? = nil) {
        self.title = NoteTitle.normalized(title)
        let lines = text.replacingOccurrences(of: "\u{2028}", with: "\n").replacingOccurrences(of: "\u{2029}", with: "\n")
        self.body = lines.allSatisfy(\.isWhitespace) == true ? "" : ListMarkup.normalized(lines).trimmingCharacters(in: .newlines)
        self.mentions = mentions
        self.sharing = sharing
    }

    /// Whether there is nothing to save.
    internal var isEmpty: Bool {
        return self.title.isEmpty == true && self.body.isEmpty == true
    }

    /// What the file is named after: the title, or without one the start of the text.
    internal var name: String {
        return self.title.isEmpty == true ? String(self.body.prefix { $0.isNewline == false }) : self.title
    }
}
