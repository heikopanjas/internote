import Foundation

/// Finds org's blocks, such as `#+begin_src`, whose text is no ordinary one.
internal enum OrgBlocks {
    /// Whether the line at a location comes after the start of a block that hasn't ended yet.
    internal static func isInside(_ location: Int, of text: NSString) -> Bool {
        return text.substring(to: location).split(separator: "\n").reversed().lazy.compactMap(Self.isBorder).first == true
    }

    /// Whether a line starts a block (true) or ends one (false); nil for any other line.
    internal static func isBorder(_ line: some StringProtocol) -> Bool? {
        let start = line.drop(while: \.isWhitespace).prefix(8).lowercased()
        if start == "#+begin_" {
            return true
        }
        return start.hasPrefix("#+end_") == true ? false : nil
    }
}
