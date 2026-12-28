import Foundation
import Testing

@testable import Internote

struct LinkScopeTests {
    static let note = URL(filePath: "/notes/sub/a.org")

    static func page(_ text: String) -> LinkTarget? {
        return WebAddress(text).map { .page($0) }
    }

    @Test func linksCountWhereverTheyAreWritten() {
        let text = "Siehe [[https://example.com/a b][Seite]], [[id:123]] und [[file:b.org::*Teil][b]]. Auch (https://example.com/c_(d)), *http://example.com/e.*"
        let scope = LinkScope(message: "Und https://example.com/f?", attachments: [AIAttachment(title: "A", text: text, url: Self.note)])
        #expect(scope.isEmpty == false)
        for address in ["https://example.com/a%20b", "https://example.com/c_(d)", "https://example.com/e", "http://example.com/e#x", " https://example.com/f\n"] {
            #expect(scope.target(of: address) == Self.page(address.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
        #expect(scope.target(of: "id:123") == .note("id:123", from: Self.note))
        #expect(scope.target(of: "file:b.org::*Teil") == .note("file:b.org::*Teil", from: Self.note))
    }

    /// An address made up to carry something away differs from those that are written somewhere.
    @Test(arguments: [
        "https://example.com/", "https://example.com/a?q=2", "https://example.com/a?q=1&secret=x", "https://example.com/A?q=1", "https://example.com:81/a?q=1",
        "https://sub.example.com/a?q=1", "id:124", "file:b.org", "123", "[[id:123]]", ""
    ])
    func whatIsNotWrittenIsRefused(link: String) {
        let scope = LinkScope(message: "https://example.com/a?q=1 [[id:123]]", attachments: [])
        #expect(scope.target(of: "https://example.com/a?q=1") != nil)
        #expect(scope.target(of: link) == nil)
    }

    @Test func aPageLeadsToOtherPagesOnly() {
        var scope = LinkScope(message: "Nothing here, not even mailto:a@example.com or [[*Heading]]", attachments: [])
        #expect(scope.isEmpty == true)
        scope.add("[[id:123][x]] [[file:b.org][y]] [[https://example.com/a][z]]", from: .page)
        #expect(scope.target(of: "id:123") == nil)
        #expect(scope.target(of: "file:b.org") == nil)
        #expect(scope.target(of: "https://example.com/a") == Self.page("https://example.com/a"))
    }

    @Test func theFirstPlaceOfALinkCounts() {
        var scope = LinkScope(message: "[[file:b.org]]", attachments: [])
        scope.add("[[file:b.org]]", from: .note(Self.note))
        #expect(scope.target(of: "file:b.org") == .note("file:b.org", from: nil))
    }
}
