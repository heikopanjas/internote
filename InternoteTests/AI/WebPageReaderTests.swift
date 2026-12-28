import Foundation
import Testing

@testable import Internote

struct WebPageReaderTests {
    static let address = "https://example.com/a"

    static func page(at address: String = Self.address, title: String = "", _ text: String, isShortened: Bool = false) throws -> WebPage {
        return WebPage(address: try #require(WebAddress(address)), title: title, text: text, isShortened: isShortened)
    }

    func read(_ page: WebStub.Page?, limit: Int = 100) async throws -> WebPage {
        let web = WebStub(page.map { [Self.address: $0] } ?? [:])
        return try await WebPageReader(web: web).page(at: try #require(WebAddress(Self.address)), limit: limit)
    }

    @Test func pagesAndTextsAreRead() async throws {
        #expect(
            try await self.read(WebStub.Page(body: Data("<title>T</title><p>Text <a href='b'>b</a>".utf8), url: "https://new.example.com/x/"))
                == Self.page(at: "https://new.example.com/x/", title: "T", "Text [[https://new.example.com/x/b][b]]"))
        for type in ["text/plain", "text/markdown", "application/json", "application/ld+json"] {
            #expect(try await self.read(WebStub.Page(body: Data("\n{\"ü\"} \n".utf8), type: type)) == Self.page("{\"ü\"}"))
        }
        #expect(try await self.read(WebStub.Page(body: Data([0xFC]), type: "text/plain", encoding: "iso-8859-1")).text == "ü")
        #expect(try await self.read(WebStub.Page(body: Data("ü".utf8), type: "text/plain", encoding: "unknown")).text == "ü")
    }

    @Test func aLongPageIsShortened() async throws {
        #expect(try await self.read(WebStub.Page(body: Data("abcdef".utf8), type: "text/plain"), limit: 3) == Self.page("abc", isShortened: true))
        let large = Data("a".utf8) + Data(repeating: UInt8(ascii: " "), count: WebPageReader.maximumSize)
        #expect(try await self.read(WebStub.Page(body: large, type: "text/plain")) == Self.page("a", isShortened: true))
    }

    @Test(arguments: [
        (nil, WebPageError.unreachable), (WebStub.Page(body: Data(), status: 404), .status(404)), (WebStub.Page(body: Data(), status: 302), .redirected(to: nil)),
        (WebStub.Page(body: Data(), status: 301, location: "/b"), .redirected(to: WebAddress("https://example.com/b"))),
        (WebStub.Page(body: Data(), status: 302, location: "https://127.0.0.1/"), .redirected(to: nil)),
        (WebStub.Page(body: Data("%PDF".utf8), type: "application/pdf"), .unsupportedType), (WebStub.Page(body: Data("<script>a()</script>".utf8)), .noText),
        (WebStub.Page(body: Data("a".utf8), type: nil), .unsupportedType), (WebStub.Page(body: Data("a".utf8), url: "https://127.0.0.1/"), .unreachable)
    ])
    func whatCantBeReadSaysWhy(page: WebStub.Page?, error: WebPageError) async {
        await #expect(throws: error) { try await self.read(page) }
    }

    @Test func everyReasonIsDifferent() {
        let reasons = [WebPageError.unreachable, .status(404), .redirected(to: nil), .unsupportedType, .noText].map(\.reason)
        #expect(Set(reasons).count == 5)
        #expect(reasons[1].contains("404") == true)
    }
}
