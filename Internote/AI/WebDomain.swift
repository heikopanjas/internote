import Foundation

/// A website the user always allows to be read, with its subdomains.
internal struct WebDomain: Hashable, Comparable, Sendable {
    /// Such as `github.com`, in lowercase and without `www.`.
    internal let name: String

    /// Takes a name or any address on the website; nil when it is no website on the public web.
    internal init?(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let address = WebAddress(text.contains("://") == true ? text : "https://\(text)") else {
            return nil
        }
        self.init(of: address)
    }

    /// The website a page is on.
    internal init(of address: WebAddress) {
        let host = address.host
        let short = host.hasPrefix("www.") == true ? String(host.dropFirst(4)) : host
        // `www.com` is a website itself.
        self.name = short.contains(".") == true ? short : host
    }

    /// Whether a page is on this website. One on a port of its own may be a different service, so it isn't.
    internal func covers(_ address: WebAddress) -> Bool {
        return address.url.port == nil && (address.host == self.name || address.host.hasSuffix(".\(self.name)") == true)
    }

    internal static func < (first: WebDomain, second: WebDomain) -> Bool {
        return first.name < second.name
    }
}
