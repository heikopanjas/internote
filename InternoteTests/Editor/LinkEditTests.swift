import Foundation
import Testing

@testable import Internote

struct LinkEditTests {
    /// The text with a link to `x` titled `T`; `|` is the caret, or both ends of the selection. Nil where no link can go.
    func linked(_ marked: String, title: String? = "T") -> String? {
        let parts = marked.components(separatedBy: "|")
        let selection = NSRange(location: (parts[0] as NSString).length, length: parts.count > 2 ? (parts[1] as NSString).length : 0)
        let text = parts.joined() as NSString
        return LinkEdit(text: text).place(for: selection).flatMap { place in
            LinkEdit.link(to: "x", title: title, at: place).map { text.replacingCharacters(in: place.range, with: $0) }
        }
    }

    @Test(arguments: [
        ("a |b", "a [[x][T]]b"), ("|", "[[x][T]]"), ("a |two words| b", "a [[x][two words]] b"), ("|*bold*|", "[[x][*bold*]]"), ("| |", "[[x][T]]"), ("* Ko|pf", "* Ko[[x][T]]pf"),
        ("- [ ] |Milch|\nb", "- [ ] [[x][Milch]]\nb"), ("a\n|b [1/2]|", "a\n[[x][b [1/2]\u{200B}]]"), ("|b [1] c|", "[[x][b [1] c]]"), ("a [[y][b [1] |c]]", "a [[x][b [1] c]]"),
        // In a link it gets another target, beside it there is another link.
        ("a [[y][L|ink]] b", "a [[x][Link]] b"), ("a |[[y][Link]]| b", "a [[x][Link]] b"), ("a [[y|]] b", "a [[x][T]] b"), ("a [[y][L]]| b", "a [[y][L]][[x][T]] b"),
        ("a |[[y][L]] b", "a [[x][T]][[y][L]] b"), ("#+BEGIN_QUOTE\na|\n#+END_QUOTE", "#+BEGIN_QUOTE\na[[x][T]]\n#+END_QUOTE")
    ])
    func linksGoWhereTheyCan(before: String, after: String) {
        #expect(self.linked(before) == after)
    }

    @Test(arguments: [
        "| a|", "#+TITLE: a|", "# a|", ": a|", "|a\nb|", "|a [[y][L]]| b", "a [[y][L|ink]] b|", "#+BEGIN_SRC\na|\n#+END_SRC", "#+BEGIN_EXAMPLE\n|\n#+END_EXAMPLE"
    ])
    func otherPlacesHaveNone(text: String) {
        if text == "| a|" {
            // Tables have the sign for the caret themselves.
            #expect(LinkEdit(text: "| a |").place(for: NSRange(location: 3, length: 0)) == nil)
        }
        else {
            #expect(self.linked(text) == nil)
        }
    }

    @Test func aLinkWithoutATextShowsItsTarget() throws {
        #expect(self.linked("a |", title: nil) == "a [[x]]")
        #expect(self.linked("a |", title: " ") == "a [[x]]")
        let place = try #require(LinkEdit(text: "").place(for: NSRange(location: 0, length: 0)))
        for target in ["", "file:a[1].org", "a\nb"] {
            #expect(LinkEdit.link(to: target, title: "T", at: place) == nil)
        }
    }

    @Test(arguments: [
        ("https://orgmode.org", "https://orgmode.org"), (" orgmode.org ", "https://orgmode.org"), ("orgmode.org/a?b=[1]", "https://orgmode.org/a?b=%5B1%5D"),
        ("localhost.test:8080/x", "https://localhost.test:8080/x"), ("HTTP://a.b", "HTTP://a.b"), ("mailto:a@b.de", "mailto:a@b.de"), ("Einkauf", nil), ("a b.org", nil), ("", nil),
        ("https://", nil), ("mailto:a", nil), ("1.5", nil), ("file:a.org", nil), ("z.B", nil)
    ])
    func addressesAreRecognized(typed: String, address: String?) {
        #expect(LinkAddress.address(typed) == address)
    }
}
