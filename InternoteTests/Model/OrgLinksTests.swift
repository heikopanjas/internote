import Foundation
import IntertextCore
import IntertextOrg
import Testing

@testable import Internote

/// The app and Intertext find the same links in a note.
struct OrgLinksTests {
    @Test(arguments: [
        ("[[id:x][part ] end]]", "id:x", "part ] end"), ("[[id:x][see [1] now]]", "id:x", "see [1] now"), ("[[id:x][ends]]]", "id:x", "ends"),
        ("[[file:B\\].org][go]]", "file:B\\].org", "go"),
        ("[[a\\\\]]", "a\\\\", nil), ("[[a\\b]]", "a\\b", nil), ("[[a [[b][c]]", "b", "c")
    ])
    func bracketsAreReadAsInOrg(text: String, target: String, label: String?) throws {
        let match = try #require(OrgLinks.matches(in: text).first)
        #expect(match.target == target)
        #expect(match.label.map(String.init) == label)
        #expect(OrgLinks.matches(in: text).count == 1)
    }

    @Test(arguments: UInt64(0) ..< 20)
    func linksAreThoseTheParserFinds(seed: UInt64) {
        var random = FileDrawerTests.Generator(seed: seed)
        for _ in 0 ..< 300 {
            let text =
                "a " + (0 ..< Int.random(in: 1 ... 12, using: &random)).map { _ in ["[", "]", "[[", "]]", "][", "\\", "x", "é", " "].randomElement(using: &random) ?? "" }.joined() + " z"
            var parsed: [String] = []
            if case .paragraph(let paragraph)? = OrgParser().syntaxTree(text).nodes.first {
                parsed = paragraph.inlines.compactMap { inline in
                    // One with an empty label is only text in a note.
                    guard case .link(let link) = inline, link.labelSpan != nil || text.utf8.dropFirst(link.targetSpan.end.utf8Offset + 1).first == UInt8(ascii: "]") else {
                        return nil
                    }
                    return String(decoding: text.utf8.dropFirst(link.span.start.utf8Offset).prefix(link.span.end.utf8Offset - link.span.start.utf8Offset), as: UTF8.self)
                }
            }
            #expect(OrgLinks.matches(in: text).map { String(text[$0.range]) } == parsed, "\(text)")
        }
    }

    /// As `org-link-make-string` writes them: what is seen stays the same.
    @Test(arguments: [("a]]b", "a]\u{200B}]b"), ("x]", "x]\u{200B}"), ("[1]", "[1]\u{200B}"), ("]]]", "]\u{200B}]\u{200B}]\u{200B}"), ("a ] b", "a ] b"), ("", "")])
    func labelsKeepTheirBrackets(text: String, label: String) throws {
        #expect(OrgLinks.label(text) == label)
        let place = LinkEdit.Place(range: NSRange(location: 0, length: 0), label: text)
        let link = try #require(LinkEdit.link(to: "id:x", title: nil, at: place))
        #expect(OrgLinks.matches(in: link).first?.label.map(String.init) == (text.isEmpty == true ? nil : label))
    }
}
