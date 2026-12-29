/// The lines of a source with their places in UTF-8 bytes. A line ends with LF, CRLF, or CR, as Intertext reads them, also mixed in one file.
///
/// Everything that reads a note's header goes through this: a reader that missed one of the endings would miss that a note is private.
internal struct SourceLines: Sequence, IteratorProtocol {
    internal struct Line {
        /// Without the ending.
        internal let bytes: Substring.UTF8View
        /// LF, CRLF, or CR; empty at the end of a source without a final one.
        internal let ending: Substring.UTF8View
        /// Where the line starts, in bytes.
        internal let start: Int

        internal var text: String {
            return String(decoding: self.bytes, as: UTF8.self)
        }

        /// The place of the line without its ending.
        internal var range: Range<Int> {
            return self.start ..< self.start + self.bytes.count
        }

        /// Where the next line starts, or the source ends.
        internal var end: Int {
            return self.range.upperBound + self.ending.count
        }
    }

    private var rest: Substring.UTF8View
    private var offset = 0

    internal init(_ source: String) {
        self.rest = Substring(source).utf8
    }

    internal static func isBreak(_ byte: UInt8) -> Bool {
        return byte == UInt8(ascii: "\n") || byte == UInt8(ascii: "\r")
    }

    internal mutating func next() -> Line? {
        guard self.rest.isEmpty == false else {
            return nil
        }
        let ending = self.rest.firstIndex(where: Self.isBreak) ?? self.rest.endIndex
        var after = ending
        if ending < self.rest.endIndex {
            after = self.rest.index(after: ending)
            if self.rest[ending] == UInt8(ascii: "\r"), after < self.rest.endIndex, self.rest[after] == UInt8(ascii: "\n") {
                after = self.rest.index(after: after)
            }
        }
        let line = Line(bytes: self.rest[..<ending], ending: self.rest[ending ..< after], start: self.offset)
        self.offset = line.end
        self.rest = self.rest[after...]
        return line
    }
}
