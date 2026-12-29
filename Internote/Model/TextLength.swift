import Foundation

/// How long a text is.
internal struct TextLength: Equatable, Sendable {
    internal let words: Int
    /// With spaces, without line breaks.
    internal let characters: Int

    internal init(of text: String) {
        var words = 0
        text.enumerateSubstrings(in: text.startIndex ..< text.endIndex, options: [.byWords, .substringNotRequired]) { _, _, _, _ in
            words += 1
        }
        self.words = words
        self.characters = text.lazy.filter { $0.isNewline == false }.count
    }

    internal var wordsText: String {
        return self.words == 1 ? String(localized: "1 word") : String(localized: "\(self.words.formatted()) words")
    }

    /// Both numbers.
    internal var text: String {
        let characters = self.characters == 1 ? String(localized: "1 character") : String(localized: "\(self.characters.formatted()) characters")
        return "\(self.wordsText), \(characters)"
    }
}
