import Foundation
import Testing

@testable import Internote

struct HTMLTextTests {
    static func read(_ html: String, encoding: String? = nil) throws -> HTMLText {
        return HTMLText(Data(html.utf8), encoding: encoding, address: try #require(WebAddress("https://example.com/docs/page")))
    }

    @Test func aPageBecomesOrgLikeText() throws {
        let page = try Self.read(
            """
            <!DOCTYPE html><html><head><title> Grüße &amp;
             mehr</title><style>p{}</style><script>var a='<p>no</p>';</script></head>
            <body><nav><a href="/n">Weg</a></nav><main><header><h1>Hé&nbsp;llo</h1></header><p>One <b>t</b>wo, <a href="/a?b=1&c=2">a
             <i>li</i>nk</a>. <a href="#here">Here</a><a href="other"> next </a>end<br>line<p>Three<!-- no --></p>
            <h2></h2><ul><li>x<li><p>y</p><ol><li>z</ul>
            <table><tr><th>A<th>B<tr><td>1<td>2</table><pre>  let a
              b
            </pre><div>after</div><h3><a href="https://b.example.com/"><div>A</div><div>[card]</div></a></h3><p hidden>Ignore this</p><p aria-hidden="true">x</p></main><footer>F</footer></body></html>
            """)
        #expect(page.title == "Grüße & mehr")
        #expect(
            page.text == """
                * Hé llo

                One two, [[https://example.com/a?b=1&c=2][a link]]. Here [[https://example.com/docs/other][next]] end
                line

                Three

                - x
                - y
                  - z

                A | B
                1 | 2

                  let a
                  b


                after

                *** [[https://b.example.com/][A (card)]]
                """)
    }

    @Test(arguments: [
        ("<body>a<article>b</article></body>", "b"), ("<body>a<article>b</article><article>c</article></body>", "a\n\nb\n\nc"), ("<div>a</div><div role=main>b</div>", "b"),
        ("<main><script>x</script></main><p>a</p>", "a"), ("<nav>a</nav>", ""), ("", ""), ("<a href='/x'></a><a href='mailto:a@b.de'>Mail</a>", "Mail"), ("just text", "just text")
    ])
    func theMainPartIsFound(html: String, text: String) throws {
        #expect(try Self.read(html).text == text)
    }

    /// As on GitHub, where the tabs of a project are next to its text.
    @Test func theNavigationsLinksComeFirst() throws {
        let tabs = "<li><a href='/a'>A <b>12</b></a><li><a href='/a'>A</a><li><a href='#x'>X</a><li hidden><a href='/h'>H</a>"
        let page = try Self.read("<nav><a href='/all'>All</a></nav><main><nav><ul>\(tabs)</ul></nav><p>Text</main>")
        #expect(page.text == "Navigation:\n- [[https://example.com/a][A 12]]\n\nText")
        #expect(try Self.read("<main><nav><a href='#x'>X</a></nav>Text</main>").text == "Text")
        let many = (0 ..< 80).map { "<a href='/\($0)'>\($0)</a>" }.joined()
        #expect(try Self.read("<nav>\(many)</nav>Text").text.components(separatedBy: "\n- ").count == 51)
    }

    @Test func linksStartWhereThePageSays() throws {
        #expect(try Self.read("<head><base href='/v2/'></head><a href='a'>A</a>").text == "[[https://example.com/v2/a][A]]")
    }

    @Test func theEncodingIsFound() throws {
        let address = try #require(WebAddress("https://example.com/"))
        let latin = Data([0x3C, 0x70, 0x3E, 0xFC])  // <p>ü
        #expect(HTMLText(latin, encoding: "iso-8859-1", address: address).text == "ü")
        let declared = Data("<meta charset=\"windows-1252\">".utf8) + latin
        #expect(HTMLText(declared, encoding: nil, address: address).text == "ü")
    }

    /// No page can make the app run out of stack.
    @Test func aDeeplyNestedPageIsRead() throws {
        let page = try Self.read(String(repeating: "<div>", count: 50_000) + "a")
        #expect(page.title == "")
    }
}
