import IntertextText
import Testing

@testable import Internote

struct SourceMergeTests {
    /// The text with the edit, where the change made `new` out of `old` before.
    static func merged(_ range: Range<Int>, _ text: String, _ old: String, _ new: String) throws -> (text: String, isOverlapping: Bool) {
        let merge = SourceMerge(TextReplacement(range: range, text: text), from: TextSnapshot(old), to: TextSnapshot(new))
        return (try TextSnapshot(new).replacing([merge.edit].compactMap(\.self)).string, merge.isOverlapping)
    }

    @Test(arguments: [
        // Before, behind, and right at an insertion, where what is typed stays behind a new drawer.
        (0 ..< 1, "x", "ab\nc", "ab\nNEU\nc", "xb\nNEU\nc", false), (3 ..< 4, "x", "ab\nc", "ab\nNEU\nc", "ab\nNEU\nx", false), (0 ..< 0, "x", "ab", "NEU\nab", "NEU\nxab", false),
        (3 ..< 3, "ü", "äb", "Näb", "Näbü", false), (2 ..< 3, "", "abc", "bc", "b", false),
        // Between two other changes, and in lines that moved together.
        (4 ..< 5, "x", "a\nb\ncd\ne", "NEU\nA\nb\ncd\nE\nf", "NEU\nA\nb\nxd\nE\nf", false), (0 ..< 4, "x", "a\nb\n", "0\na\nb\n", "0\nx", false),
        // Behind the last line, and across lines with something new between them.
        (2 ..< 2, "x", "a\n", "0\na\n", "0\na\nx", false), (0 ..< 3, "x", "a\nb", "a\n0\nb", "a\n0\nxb", true), (0 ..< 0, "x", "", "a", "ax", false),
        // In what changed.
        (1 ..< 2, "x", "abcd", "aBCd", "aBCxd", true), (1 ..< 2, "", "abcd", "aBCd", "aBCd", true), (0 ..< 4, "x", "abcd", "aBCd", "aBCxd", true),
        (1 ..< 3, "x", "abcd", "ad", "axd", true),
        // Nothing changed.
        (1 ..< 2, "x", "abc", "abc", "axc", false)
    ])
    func editsFindTheirPlace(range: Range<Int>, text: String, old: String, new: String, expected: String, isOverlapping: Bool) throws {
        let merged = try Self.merged(range, text, old, new)
        #expect(merged == (expected, isOverlapping))
    }
}
