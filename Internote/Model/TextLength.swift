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

    /// Counts off the main actor: a long note takes a while.
    @concurrent
    internal static func measured(_ text: String) async -> TextLength {
        return TextLength(of: text)
    }
}
