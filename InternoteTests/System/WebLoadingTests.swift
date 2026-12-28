import Foundation
import Testing

@testable import Internote

struct WebLoadingTests {
    func load(_ text: String, within websites: [WebDomain]? = nil, limit: Int = 5_000) async throws -> (data: Data, response: URLResponse) {
        return try await WebProtocolStub.session().load(try #require(WebAddress(text)), within: websites, limit: limit)
    }

    @Test func pagesAreLoadedUpToALimit() async throws {
        #expect(try await self.load("https://limit.example.com/").data.count == 1_000)
        #expect(try await self.load("https://limit.example.com/", limit: 10).data.count == 10)
    }

    @Test func pagesDontLearnWhoAsks() async throws {
        let session = WebProtocolStub.session()
        let address = try #require(WebAddress("https://stranger.example.com/a"))
        for _ in 0 ..< 2 {
            _ = try await session.load(address, within: nil, limit: 10)
        }
        let requests = WebProtocolStub.requests(to: "stranger.example.com")
        #expect(requests.count == 2)
        for request in requests {
            let names = Set((request.allHTTPHeaderFields ?? [:]).keys.map { $0.lowercased() })
            #expect(names.isDisjoint(with: ["cookie", "authorization", "x-api-key", "referer"]) == true)
        }
        let configuration = URLSessionConfiguration.webPages
        #expect(configuration.httpCookieStorage == nil)
        #expect(configuration.urlCredentialStorage == nil)
        #expect(configuration.urlCache == nil)
    }

    @Test func redirectsAreFollowedOnTheWebOnly() async throws {
        let moved = try await self.load("https://redirect.example.com/start?to=http://new.example.com/page")
        #expect(moved.response.url?.absoluteString == "https://new.example.com/page")
        #expect((moved.response as? HTTPURLResponse)?.statusCode == 200)
        let inside = try await self.load("https://redirect.example.com/start?to=https://127.0.0.1/admin")
        #expect((inside.response as? HTTPURLResponse)?.statusCode == 302)
        #expect(WebProtocolStub.requests(to: "127.0.0.1").isEmpty == true)
    }

    /// Another website doesn't even hear of an address that came from a model.
    @Test func redirectsStayOnTheWebsitesGiven() async throws {
        let websites = [try #require(WebDomain("trusted.example.org"))]
        let inside = try await self.load("https://trusted.example.org/start?to=https://docs.trusted.example.org/a", within: websites)
        #expect(inside.response.url?.absoluteString == "https://docs.trusted.example.org/a")
        let outside = try await self.load("https://trusted.example.org/start?to=https://evil.example.net/?q=secret", within: websites)
        #expect((outside.response as? HTTPURLResponse)?.statusCode == 302)
        #expect((outside.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "location") == "https://evil.example.net/?q=secret")
        #expect(WebProtocolStub.requests(to: "evil.example.net").isEmpty == true)
    }
}
