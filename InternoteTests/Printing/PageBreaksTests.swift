import Foundation
import Testing

@testable import Internote

struct PageBreaksTests {
    /// Lines 10 points high, one for each character: a letter is a line of that paragraph, `_` a blank line, and a capital letter a heading.
    static func lines(_ text: String) -> [PageBreaks.Line] {
        return text.enumerated().map { index, character in
            let paragraph = character == "_" ? 1_000 + index : Int(character.asciiValue ?? 0)
            return PageBreaks.Line(
                top: CGFloat(index) * 10, bottom: CGFloat(index + 1) * 10, paragraph: paragraph, isBlank: character == "_", leadsOn: character.isUppercase)
        }
    }

    /// The text of each page.
    static func pages(_ text: String, first: Int, others: Int) -> [String] {
        return PageBreaks.pages(Self.lines(text), firstHeight: CGFloat(first) * 10, height: CGFloat(others) * 10).map { range in
            return String(Array(text)[range])
        }
    }

    @Test(
        arguments: [
            // Everything fits, and a full page isn't followed by an empty one.
            ("aabb", 4, 4, ["aabb"]), ("aabb__", 4, 4, ["aabb"]),
            // The first page has less room.
            ("aabbccdd", 2, 4, ["aa", "bbcc", "dd"]),
            // Blank lines don't start a page.
            ("aa__bb", 3, 3, ["aa_", "bb"]), ("__aa", 3, 3, ["aa"]),
            // No first or last line of a paragraph alone.
            ("aabbbb", 3, 4, ["aa", "bbbb"]), ("aaaabb", 3, 4, ["aa", "aabb"]), ("aaabb", 4, 4, ["aaa", "bb"]), ("ccaaabb", 4, 5, ["cc", "aaabb"]),
            // A heading stays with two lines.
            ("aabbHcc", 5, 5, ["aabb", "Hcc"]), ("aabHccd", 5, 5, ["aab", "Hccd"]), ("aabHccd", 6, 6, ["aabHcc", "d"]), ("aa_H_cc", 5, 5, ["aa_", "H_cc"]),
            // Where nothing fits, a page ends where it is full.
            ("HIJKL", 2, 2, ["HI", "JK", "L"]), ("aaaaaa", 1, 1, ["a", "a", "a", "a", "a", "a"])
        ] as [(String, Int, Int, [String])])
    func pagesEndWhereTheTextAllowsIt(text: String, first: Int, others: Int, expected: [String]) {
        #expect(Self.pages(text, first: first, others: others) == expected)
    }

    @Test func thereIsAlwaysAPage() {
        #expect(PageBreaks.pages([], firstHeight: 10, height: 10) == [0 ..< 0])
        #expect(Self.pages("___", first: 2, others: 2) == [""])
        // A line higher than the paper has a page of its own.
        let high = [PageBreaks.Line(top: 0, bottom: 500, paragraph: 0), PageBreaks.Line(top: 500, bottom: 510, paragraph: 1)]
        #expect(PageBreaks.pages(high, firstHeight: 100, height: 100) == [0 ..< 1, 1 ..< 2])
    }
}
