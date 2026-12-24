/// What the capture panel holds: the text, whose first line with text is the title and the rest the body, and the contexts and
/// tags typed in it, which left the text.
internal struct CaptureDraft: Equatable, Sendable {
    internal var text: String
    internal var mentions: [Mention]

    /// Line and paragraph separators, which a text view inserts for Shift-Return, become newlines: org files break lines
    /// only with newlines. No-break spaces in list markup become spaces, so checkboxes typed with Option held count.
    internal init(text: String = "", mentions: [Mention] = []) {
        self.mentions = mentions
        self.text = ListMarkup.normalized(text.replacingOccurrences(of: "\u{2028}", with: "\n").replacingOccurrences(of: "\u{2029}", with: "\n"))
    }

    /// Whether there is nothing to save.
    internal var isEmpty: Bool {
        return self.text.allSatisfy(\.isWhitespace)
    }

    internal var title: String {
        return self.lines.title
    }

    internal var body: String {
        return self.lines.body
    }

    private var lines: (title: String, body: String) {
        let lines = self.text.split(separator: "\n", omittingEmptySubsequences: false)
        let titleIndex = lines.firstIndex { $0.allSatisfy(\.isWhitespace) == false } ?? lines.endIndex
        let title = titleIndex < lines.endIndex ? lines[titleIndex].trimmingCharacters(in: .whitespaces) : ""
        let rest = lines[min(titleIndex + 1, lines.endIndex)...].joined(separator: "\n")
        return (title, rest.trimmingCharacters(in: .newlines))
    }
}
