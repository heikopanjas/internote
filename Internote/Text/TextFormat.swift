import Foundation

/// The formats org has for a piece of text, by the marker around it.
internal enum TextFormat: Character, CaseIterable, Sendable {
    case bold = "*"
    case italic = "/"
    case underline = "_"
    case strikethrough = "+"
    case code = "~"

    internal var displayName: String {
        switch self {
            case .bold:
                return String(localized: "Bold")
            case .italic:
                return String(localized: "Italic")
            case .underline:
                return String(localized: "Underline")
            case .strikethrough:
                return String(localized: "Strikethrough")
            case .code:
                return String(localized: "Code")
        }
    }

    /// The format of a marker in a note. Org's verbatim text, `=text=`, looks like code.
    internal init?(marker: Character) {
        self.init(rawValue: marker == "=" ? "~" : marker)
    }

    /// Org takes a marker only next to white space, these characters, or the edge of the line and of other emphasis.
    private static let opening: Set<Character> = ["-", "(", "[", "{", "'", "\""]
    private static let closing: Set<Character> = ["-", ".", ",", ":", "!", "?", ";", "'", "\"", ")", "}", "["]

    internal static func canOpen(after character: Character) -> Bool {
        return character.isWhitespace == true || Self.opening.contains(character) == true
    }

    internal static func canClose(before character: Character) -> Bool {
        return character.isWhitespace == true || Self.closing.contains(character) == true
    }
}
