/// What the capture panel holds: the text, whose first line with text is the title and the rest the body, a context, and
/// tags.
internal struct CaptureDraft: Equatable, Sendable {
    internal var text: String
    internal var context: String
    internal var tags: [String]

    /// Line and paragraph separators, which a text view inserts for Shift-Return, become newlines: org files break lines
    /// only with newlines. No-break spaces in list markup become spaces, so checkboxes typed with Option held count.
    internal init(text: String = "", context: String = "", tags: [String] = []) {
        self.text = ListMarkup.normalized(text.replacingOccurrences(of: "\u{2028}", with: "\n").replacingOccurrences(of: "\u{2029}", with: "\n"))
        self.context = context
        self.tags = tags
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

    /// The context, trimmed; nil means Inbox.
    internal var trimmedContext: String? {
        let context = self.context.trimmingCharacters(in: .whitespaces)
        return context.isEmpty == true ? nil : context
    }

    /// The tags as org allows them: spaces and other characters org tags can't hold become `_`, empty ones and repeats,
    /// ignoring case, are dropped.
    internal var orgTags: [String] {
        var seen = Set<String>()
        return self.tags.map { tag in
            let trimmed = tag.trimmingCharacters(in: .whitespaces)
            return String(trimmed.map { $0.isLetter == true || $0.isNumber == true || "_@#%".contains($0) == true ? $0 : "_" })
        }
        .filter { $0.isEmpty == false && seen.insert($0.lowercased()).inserted == true }
    }

    private var lines: (title: String, body: String) {
        let lines = self.text.split(separator: "\n", omittingEmptySubsequences: false)
        let titleIndex = lines.firstIndex { $0.allSatisfy(\.isWhitespace) == false } ?? lines.endIndex
        let title = titleIndex < lines.endIndex ? lines[titleIndex].trimmingCharacters(in: .whitespaces) : ""
        let rest = lines[min(titleIndex + 1, lines.endIndex)...].joined(separator: "\n")
        return (title, rest.trimmingCharacters(in: .newlines))
    }
}
