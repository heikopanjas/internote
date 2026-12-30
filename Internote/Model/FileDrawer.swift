import Foundation

/// The property drawer of the file, read as Intertext does: the first lines that aren't blank, perhaps indented, each a property up to `:END:`.
///
/// Anything else, such as a drawer someone hasn't finished, is no drawer but text, and text is never hidden.
internal enum FileDrawer {
    /// Where the drawer is in the source, in UTF-8 bytes, from the start of its first line to the start of the line after it; nil without one.
    internal static func range(in source: String) -> Range<Int>? {
        var lines = SourceLines(source)
        var first = lines.next()
        while let line = first, line.bytes.allSatisfy({ $0 == UInt8(ascii: " ") || $0 == UInt8(ascii: "\t") }) == true {
            first = lines.next()
        }
        guard let start = first, Self.isDelimiter(start.text, "PROPERTIES") == true else {
            return nil
        }
        while let line = lines.next() {
            if Self.isDelimiter(line.text, "END") == true {
                return start.start ..< line.end
            }
            guard line.text.wholeMatch(of: /(?s) *:[^\s:]+:(?: .*)?/) != nil else {
                return nil
            }
        }
        return nil
    }

    private static func isDelimiter(_ line: String, _ name: String) -> Bool {
        return line.trimmingCharacters(in: CharacterSet(charactersIn: " ")).uppercased() == ":\(name):"
    }
}
