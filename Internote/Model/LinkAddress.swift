import Foundation

/// A web or mail address typed into the link field.
internal enum LinkAddress {
    /// The address as a link needs it, with `https://` when only the website was typed; nil for anything else, such as the title of a note.
    internal static func address(_ typed: String) -> String? {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.isEmpty == false, text.contains(where: \.isWhitespace) == false else {
            return nil
        }
        if text.wholeMatch(of: /(?:https?:\/\/[^\/]+.*|mailto:.+@.+)/.ignoresCase()) != nil {
            return Self.encoded(text)
        }
        guard text.wholeMatch(of: /[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}(?::\d+)?(?:[\/?#].*)?/) != nil else {
            return nil
        }
        return Self.encoded("https://\(text)")
    }

    /// Brackets would end the link.
    private static func encoded(_ address: String) -> String {
        return address.replacing("[", with: "%5B").replacing("]", with: "%5D")
    }
}
