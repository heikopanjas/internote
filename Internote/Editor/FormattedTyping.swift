import Foundation

/// What is typed after a format was turned on without a selection. The markers go around everything typed since, without the white space at
/// its ends, where org doesn't take them; so a space typed after a word is outside until the next word brings it in.
internal struct FormattedTyping: Equatable {
    /// Where the typed text starts.
    internal let start: Int
    internal let formats: [TextFormat]
    internal var typed = ""

    /// Code comes innermost, since org takes no format inside it.
    internal init(start: Int, formats: [TextFormat]) {
        self.start = start
        self.formats = formats.filter { $0 != .code } + formats.filter { $0 == .code }
    }

    /// The typed text with its markers.
    internal var source: String {
        let core = self.typed.trimmingCharacters(in: .whitespaces)
        guard core.isEmpty == false else {
            return self.typed
        }
        let leading = String(self.typed.prefix(while: \.isWhitespace))
        let trailing = String(self.typed.dropFirst(leading.count + core.count))
        let markers = String(self.formats.map(\.rawValue))
        return "\(leading)\(markers)\(core)\(String(markers.reversed()))\(trailing)"
    }

    /// Whether typing this goes on in the format: no new line, no marker that would end it, and no sign that starts a context or tag.
    internal func takes(_ text: String) -> Bool {
        return text.isEmpty == false && text.contains { $0.isNewline == true || TextFormat(marker: $0) != nil || $0 == "@" || $0 == "#" } == false
    }
}
