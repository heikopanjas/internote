import IntertextText

/// Takes back a change of a note's header byte for byte, with the lines it removed at their old places and as they were written.
///
/// Its places are only right while nothing up to them changed, which it checks; what comes after them doesn't matter.
internal struct HeaderInverse: Equatable, Sendable {
    /// The source after the change, up to the last place it changed.
    private let start: String
    private let replacements: [TextReplacement]

    /// The inverse of `changes`, which don't overlap, in the source they were made in.
    internal init(of changes: [TextReplacement], in source: String) {
        let bytes = source.utf8
        var start: [UInt8] = []
        var replacements: [TextReplacement] = []
        var end = bytes.startIndex
        for change in changes.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }) {
            let lower = bytes.index(bytes.startIndex, offsetBy: change.range.lowerBound)
            let upper = bytes.index(bytes.startIndex, offsetBy: change.range.upperBound)
            start += bytes[end ..< lower]
            replacements.append(TextReplacement(range: start.count ..< start.count + change.text.utf8.count, text: String(decoding: bytes[lower ..< upper], as: UTF8.self)))
            start += change.text.utf8
            end = upper
        }
        self.start = String(decoding: start, as: UTF8.self)
        self.replacements = replacements
    }

    /// The edits that take the change back; nil when the header is another one by now.
    internal func edits(in source: String) -> [TextReplacement]? {
        return source.utf8.starts(with: self.start.utf8) == true ? self.replacements : nil
    }
}
