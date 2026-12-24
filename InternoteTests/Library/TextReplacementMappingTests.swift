import IntertextText
import Testing

@testable import Internote

struct TextReplacementMappingTests {
    static let samples: [(replacements: [TextReplacement], expected: Int?)] = [
        ([], 10),
        // Before the offset, right up to it, and an insertion at it.
        ([TextReplacement(range: 2 ..< 4, text: "")], 8),
        ([TextReplacement(range: 8 ..< 10, text: "abcd")], 12),
        ([TextReplacement(range: 10 ..< 10, text: "ä")], 12),
        // After it.
        ([TextReplacement(range: 11 ..< 12, text: "abcd")], 10),
        // At it: a ticked box is the same item, other text isn't.
        ([TextReplacement(range: 10 ..< 13, text: "[X]")], 10),
        ([TextReplacement(range: 10 ..< 13, text: "")], nil),
        // Over it.
        ([TextReplacement(range: 9 ..< 11, text: "xx")], nil),
        // Several count in the text before all of them.
        ([TextReplacement(range: 20 ..< 21, text: "abc"), TextReplacement(range: 0 ..< 0, text: "abc"), TextReplacement(range: 5 ..< 6, text: "")], 12)
    ]

    @Test(arguments: Self.samples)
    func anOffsetFollowsItsText(replacements: [TextReplacement], expected: Int?) {
        #expect(replacements.mapped(10) == expected)
    }
}
