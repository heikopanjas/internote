import Foundation

/// A context or a tag of a note.
///
/// Both are org file tags in the note's `#+FILETAGS:` line, a context with a leading `@`: `:@Recipes:german:`. They are typed in
/// the text as `@Recipes` or `#german`, which leaves the text once it is finished. Names are made of letters, digits, and `_`,
/// the characters org allows in tags; a `-` becomes `_`, since Emacs can't search for a tag with one. Names are the same when
/// their keys are: case never matters.
internal struct Mention: Hashable, Sendable {
    internal enum Kind: Character, CaseIterable, Sendable {
        case context = "@"
        case tag = "#"
    }

    /// A mention in the text, being typed or just finished: the sign and what follows it, in UTF-16 units of the whole text.
    internal struct Typed: Equatable, Sendable {
        internal let kind: Kind
        /// The name as it is typed; may be empty or no valid name yet.
        internal let name: String
        internal let range: NSRange
    }

    private static let openers = Set<Character>("({\"'„“‚‘«»‹›")

    internal let kind: Kind
    internal let name: String

    internal init(kind: Kind, name: String) {
        self.kind = kind
        self.name = Self.normalized(name)
    }

    /// The context or tag an org tag stands for.
    internal init(orgTag: String) {
        let isContext = orgTag.first == Kind.context.rawValue && orgTag.count > 1
        self.init(kind: isContext == true ? .context : .tag, name: isContext == true ? String(orgTag.dropFirst()) : orgTag)
    }

    /// The tag as org writes it, without its colons.
    internal var orgTag: String {
        return self.kind == .context ? "\(self.kind.rawValue)\(self.name)" : self.name
    }

    internal func isSame(as other: Mention) -> Bool {
        return self.kind == other.kind && Self.key(self.name) == Self.key(other.name)
    }

    // MARK: - Names

    /// The name with the characters org allows.
    internal static func normalized(_ name: String) -> String {
        return name.replacingOccurrences(of: "-", with: "_")
    }

    /// The name as the interface shows it, with spaces, which org doesn't allow in tags. Only for display: the source, the typed
    /// text, and every comparison have the name itself.
    internal static func displayName(_ name: String) -> String {
        return Self.normalized(name).replacingOccurrences(of: "_", with: " ")
    }

    /// What names are compared by: normalized and lowercased, umlauts included, however they are composed.
    internal static func key(_ name: String) -> String {
        return Self.normalized(name).precomposedStringWithCanonicalMapping.lowercased()
    }

    /// Whether this can be typed as a name: it has at least one letter and doesn't end in `-` or `_`.
    internal static func isName(_ name: String) -> Bool {
        return name.allSatisfy(Self.isNameCharacter) == true && name.contains(where: \.isLetter) == true && name.last != "-" && name.last != "_"
    }

    /// The names without repeats, ignoring case; the first spelling stays.
    internal static func unique(_ names: [String]) -> [String] {
        var seen = Set<String>()
        return names.filter { seen.insert(Self.key($0)).inserted }
    }

    // MARK: - Typing

    /// The sign and the name characters right before the caret; nil without a sign that can start a mention.
    internal static func unfinished(in text: NSString, caret: Int) -> Typed? {
        let line = text.paragraphRange(for: NSRange(location: caret, length: 0))
        let before = text.substring(with: NSRange(location: line.location, length: caret - line.location))
        let name = String(before.reversed().prefix(while: Self.isNameCharacter).reversed())
        let rest = before.dropLast(name.count)
        guard let kind = rest.last.flatMap(Kind.init(rawValue:)), Self.isOpener(rest.dropLast().last) == true else {
            return nil
        }
        let length = name.utf16.count + 1
        return Typed(kind: kind, name: name, range: NSRange(location: caret - length, length: length))
    }

    /// What is typed as a finished mention, without a `-` or `_` at the end; nil when it has no valid name.
    internal static func finished(_ typed: Typed) -> Typed? {
        var name = Substring(typed.name)
        while let last = name.last, "-_".contains(last) == true {
            name.removeLast()
        }
        guard Self.isName(String(name)) == true else {
            return nil
        }
        return Typed(kind: typed.kind, name: String(name), range: NSRange(location: typed.range.location, length: name.utf16.count + 1))
    }

    /// Whether a sign typed at `location` can start a mention: not in a block such as source code, a keyword, comment, table, or
    /// fixed-width line, inline code, or a link, where it is part of what the note says.
    internal static func canStart(in text: NSString, at location: Int) -> Bool {
        let line = text.paragraphRange(for: NSRange(location: location, length: 0))
        let before = text.substring(with: NSRange(location: line.location, length: location - line.location))
        let isInMarkup =
            before.prefixMatch(of: /\s*(?:#\+|# |: |\|)/) != nil || before.firstMatch(of: /(?:^|[\s({'"])[=~][^\s=~][^=~]*$/) != nil
            || Self.endsInLink(before)
        guard Self.isOpener(before.last) == true, isInMarkup == false else {
            return false
        }
        let lines = text.substring(to: line.location).split(separator: "\n").reversed().lazy.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        return lines.first { $0.hasPrefix("#+begin_") || $0.hasPrefix("#+end_") }?.hasPrefix("#+begin_") != true
    }

    /// Whether a link, `[[target][description]]`, is still open at the end of the text, in either part.
    private static func endsInLink(_ text: String) -> Bool {
        guard let start = text.range(of: "[[", options: .backwards) else {
            return false
        }
        return text[start.upperBound...].contains("]]") == false
    }

    /// Whether a sign after this character, or at the start of the text, starts a mention.
    private static func isOpener(_ character: Character?) -> Bool {
        return character.map { $0.isWhitespace == true || Self.openers.contains($0) == true } ?? true
    }

    private static func isNameCharacter(_ character: Character) -> Bool {
        return character.isLetter == true || character.isNumber == true || character == "-" || character == "_"
    }
}
