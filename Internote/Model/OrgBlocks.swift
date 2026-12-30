import Foundation

/// The blocks that are open at a place in org source, such as `#+begin_src`, whose text is no ordinary one.
///
/// Only the end with its own name ends a block, and in one whose text org doesn't read, such as source code, nothing else starts or ends one:
/// there it is all literal.
internal struct OrgBlocks {
    /// Blocks whose text org doesn't read.
    internal static let verbatim: Set<String> = ["src", "example", "export", "comment", "verse"]

    private static let pattern = try? NSRegularExpression(pattern: #"^[ \t]*#\+(?:begin|end)_\S+"#, options: [.anchorsMatchLines, .caseInsensitive])

    /// The names of the open blocks, from the outside in.
    private var open: [String] = []

    internal init() {}

    /// The blocks that are open where the line at a location starts.
    internal init(before location: Int, in text: NSString) {
        let start = text.paragraphRange(for: NSRange(location: location, length: 0)).location
        for match in [Self.pattern].compactMap(\.self).flatMap({ $0.matches(in: text as String, range: NSRange(location: 0, length: start)) }) {
            self.advance(text.substring(with: match.range))
        }
    }

    internal var isInside: Bool {
        return self.open.isEmpty == false
    }

    /// Goes on past a line. Returns whether it is the first or the last one of a block.
    @discardableResult
    internal mutating func advance(_ line: some StringProtocol) -> Bool {
        guard let match = String(line).prefixMatch(of: /(?i)\s*#\+(begin|end)_(\S+)/) else {
            return false
        }
        let name = match.output.2.lowercased()
        if match.output.1.lowercased() == "end" {
            guard self.open.last == name else {
                return false
            }
            self.open.removeLast()
            return true
        }
        guard self.open.last.map(Self.verbatim.contains) != true else {
            return false
        }
        self.open.append(name)
        return true
    }

    /// Whether the line at a location comes after the start of a block that hasn't ended yet.
    internal static func isInside(_ location: Int, of text: NSString) -> Bool {
        return OrgBlocks(before: location, in: text).isInside
    }
}
