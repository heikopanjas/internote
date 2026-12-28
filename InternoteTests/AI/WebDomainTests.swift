import Testing

@testable import Internote

struct WebDomainTests {
    @Test(arguments: [
        ("github.com", "github.com"), (" https://www.GitHub.com/a/b?c ", "github.com"), ("http://docs.github.com", "docs.github.com"), ("www.com", "www.com"),
        ("bücher.de", "xn--bcher-kva.de")
    ])
    func aWebsiteIsNamedByItsDomain(text: String, name: String) {
        #expect(WebDomain(text)?.name == name)
    }

    @Test(arguments: ["", "com", "localhost", "127.0.0.1", "*.github.com", "a b.com", "ftp://github.com", "user@github.com"])
    func otherNamesAreNone(text: String) {
        #expect(WebDomain(text) == nil)
    }

    @Test(arguments: [
        ("https://github.com/a", true), ("http://github.com", true), ("https://www.github.com/", true), ("https://a.docs.github.com/", true), ("https://evilgithub.com/", false),
        ("https://github.com.evil.org/", false), ("https://github.org/?github.com", false), ("https://github.com:8443/", false)
    ])
    func subdomainsBelongToIt(text: String, isCovered: Bool) throws {
        let domain = try #require(WebDomain("github.com"))
        #expect(domain.covers(try #require(WebAddress(text))) == isCovered)
    }
}
