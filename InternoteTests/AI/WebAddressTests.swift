import Foundation
import Testing

@testable import Internote

struct WebAddressTests {
    @Test(arguments: [
        ("http://EXAMPLE.com:80/ü?q=a b#place", "https://example.com/%C3%BC?q=a%20b"), ("https://example.com", "https://example.com/"),
        ("https://bücher.de:8443/a", "https://xn--bcher-kva.de:8443/a"), ("HTTPS://a.b-c.example.com/?", "https://a.b-c.example.com/?")
    ])
    func addressesAreMadeAlike(text: String, address: String) {
        #expect(WebAddress(text)?.url.absoluteString == address)
    }

    /// Nothing leads into the user's own network, and no password goes anywhere.
    @Test(arguments: [
        "", "example.com", "ftp://example.com/", "file:///etc/hosts", "https://", "https://127.0.0.1/", "https://127。0。0。1/", "https://0x7f.0x1/", "https://2130706433/",
        "https://1.2.3.4./", "https://[::1]/", "https://localhost/", "https://a.localhost/", "https://printer.local/", "https://router.lan/", "https://db.internal/", "https://intranet/",
        "https://user:pw@example.com/", "https://@example.com/", "https://example.com\\@evil.com/", "https://localhost%2ecom/"
    ])
    func otherAddressesAreNone(text: String) {
        #expect(WebAddress(text) == nil)
    }

    @Test func anAddressIsShortEnoughToBeShown() {
        let start = "https://example.com/"
        #expect(WebAddress(start + String(repeating: "a", count: 980)) != nil)
        #expect(WebAddress(start + String(repeating: "a", count: 981)) == nil)
    }

    @Test func aPageIsTheSameWhateverPlaceIsNamed() {
        #expect(WebAddress("https://example.com/a#b") == WebAddress("http://example.com/a"))
        #expect(WebAddress("https://example.com/a?b") != WebAddress("https://example.com/a?c"))
        #expect(WebAddress("https://example.com/")?.displayName == "example.com")
        #expect(WebAddress("https://example.com/a")?.displayName == "example.com/a")
    }
}
