import Foundation

/// The links written in org source, `[[target]]` or `[[target][label]]`, as org reads them: brackets in a target are escaped with a backslash, and a
/// label ends at the first `]]`, so it can have single ones. Checked against org 9.8.7, like Intertext's
/// parser, which also takes a link with an empty label; here that is text, as in Emacs, and shows.
internal enum OrgLinks {
    internal struct Match {
        /// The whole link.
        internal let range: Range<String.Index>
        /// As it is written, with its backslashes.
        internal let target: Substring
        internal let label: Substring?
    }

    internal static func matches(in text: String) -> [Match] {
        return text.matches(of: /(?s)\[\[((?:[^\[\]\\]|\\(?:\\\\)*[\[\]]|\\+[^\[\]])+)\](?:\]|\[((?:(?!\]\]|\n[ \t]*\n).)+)\]\])/).map { match in
            return Match(range: match.range, target: match.output.1, label: match.output.2)
        }
    }

    /// A label as org's own command writes it: where brackets would end the link, a space without a width comes between them.
    internal static func label(_ text: String) -> String {
        let label = text.replacing(/\](?=\])/, with: "]\u{200B}")
        return label.hasSuffix("]") == true ? label + "\u{200B}" : label
    }
}
