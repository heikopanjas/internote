import Foundation

/// A context or a tag written in a note's text: `@Garden-Work` or `#shopping`.
///
/// The sign starts the text or follows whitespace or an opening bracket or quote, so mail addresses, `#+KEY:` lines, and
/// `# comments` are no mentions. The name is made of letters, digits, `-`, and `_`, has at least one letter, and doesn't end
/// in `-` or `_`. Names are the same when their keys are: case never matters.
internal struct Mention: Equatable, Sendable {
    internal enum Kind: Character, CaseIterable, Sendable {
        case context = "@"
        case tag = "#"
    }

    /// The mention being typed: the sign and what follows it up to the caret, in UTF-16 units of the whole text.
    internal struct Unfinished: Equatable, Sendable {
        internal let kind: Kind
        /// The name so far; may be empty or no valid name yet.
        internal let name: String
        internal let range: NSRange
    }

    /// Stands for text that can't hold mentions, such as code or a link: neither a space nor part of a name.
    internal static let placeholder = "\u{FFFC}"
    private static let openers = Set<Character>("([{\"'„“‚‘«»‹›")

    internal let kind: Kind
    internal let name: String
    /// The sign and the name.
    internal let range: Range<String.Index>

    /// The mentions in a text, in order.
    internal static func all(in text: String) -> [Mention] {
        var mentions: [Mention] = []
        var previous: Character?
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            let next = text.index(after: index)
            if let kind = Kind(rawValue: character), Self.isOpener(previous) == true {
                var name = text[next...].prefix(while: Self.isNameCharacter)
                while name.last == "-" || name.last == "_" {
                    name.removeLast()
                }
                if name.contains(where: \.isLetter) == true {
                    mentions.append(Mention(kind: kind, name: String(name), range: index ..< name.endIndex))
                    index = name.endIndex
                    previous = name.last
                    continue
                }
            }
            previous = character
            index = next
        }
        return mentions
    }

    /// The mention the caret is at the end of; nil elsewhere, and in the middle of a name.
    internal static func unfinished(in text: NSString, caret: Int) -> Unfinished? {
        let line = text.paragraphRange(for: NSRange(location: caret, length: 0))
        let after = text.substring(with: NSRange(location: caret, length: line.upperBound - caret))
        let before = text.substring(with: NSRange(location: line.location, length: caret - line.location))
        let name = String(before.reversed().prefix(while: Self.isNameCharacter).reversed())
        let rest = before.dropLast(name.count)
        guard after.first.map(Self.isNameCharacter) != true, let kind = rest.last.flatMap(Kind.init(rawValue:)), Self.isOpener(rest.dropLast().last) == true else {
            return nil
        }
        let length = name.utf16.count + 1
        return Unfinished(kind: kind, name: name, range: NSRange(location: caret - length, length: length))
    }

    /// What names are compared by: lowercased, umlauts included, however they are composed.
    internal static func key(_ name: String) -> String {
        return name.precomposedStringWithCanonicalMapping.lowercased()
    }

    /// Whether a mention can have this name.
    internal static func isName(_ name: String) -> Bool {
        return Self.all(in: "@" + name).first?.name == name
    }

    /// The names without repeats, ignoring case; the first spelling stays.
    internal static func unique(_ names: [String]) -> [String] {
        var seen = Set<String>()
        return names.filter { seen.insert(Self.key($0)).inserted }
    }

    /// A title as it is shown: without its mentions and the space before them. A title of nothing else stays as it is.
    internal static func displayTitle(_ title: String) -> String {
        let mentions = Self.all(in: title)
        guard mentions.isEmpty == false else {
            return title
        }
        var shown = ""
        var start = title.startIndex
        for mention in mentions {
            shown += title[start ..< mention.range.lowerBound]
            while shown.last?.isWhitespace == true {
                shown.removeLast()
            }
            start = mention.range.upperBound
        }
        shown += title[start...]
        // Brackets that held nothing but mentions, and commas between them, go too, and punctuation that followed a mention at the start.
        shown = shown.replacing(/\s*(?:\([\s,;]*\)|\[[\s,;]*\]|\{[\s,;]*\})/, with: "")
        if title[..<mentions[0].range.lowerBound].allSatisfy(\.isWhitespace) == true {
            shown = String(shown.trimmingPrefix(while: { $0.isWhitespace == true || ":,;.".contains($0) == true }))
        }
        let hasText = shown.contains { $0.isWhitespace == false && $0.isPunctuation == false }
        return hasText == true ? shown.trimmingCharacters(in: .whitespaces) : title
    }

    private static func isOpener(_ character: Character?) -> Bool {
        return character.map { $0.isWhitespace == true || Self.openers.contains($0) == true } ?? true
    }

    private static func isNameCharacter(_ character: Character) -> Bool {
        return character.isLetter == true || character.isNumber == true || character == "-" || character == "_"
    }
}
