import Foundation

/// The address of a page on the public web. Two of them are equal when they lead to the same page, whatever place in it they name.
///
/// It is always `https`: macOS refuses apps anything else, and most sites that are linked with `http` have both.
internal struct WebAddress: Hashable, Sendable {
    /// Names that lead into the user's own network.
    private static let privateDomains: Set<String> = ["localhost", "local", "internal", "lan", "arpa"]

    /// The longest address, in characters, that is opened: the user has to be able to see all of it when asked.
    private static let maximumLength = 1_000

    internal let url: URL
    /// The website's name in lowercase, with foreign letters as they are sent.
    internal let host: String

    /// Nil when it isn't a web address, or none to load for a model: one with a name or password, with an IP address, or in the user's network.
    internal init?(_ text: String) {
        guard let (url, host) = URLComponents(string: text).flatMap(Self.address(of:)), url.absoluteString.count <= Self.maximumLength else {
            return nil
        }
        self.url = url
        self.host = host
    }

    private static func address(of parts: URLComponents) -> (url: URL, host: String)? {
        guard let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme) == true, parts.user == nil, parts.password == nil, let host = parts.encodedHost?.lowercased(),
            Self.isPublic(host) == true
        else {
            return nil
        }
        var parts = parts
        parts.port = scheme == "http" && parts.port == 80 ? nil : parts.port
        parts.scheme = "https"
        parts.encodedHost = host
        parts.fragment = nil
        parts.path = parts.path.isEmpty == true ? "/" : parts.path
        return parts.url.map { (url: $0, host: host) }
    }

    internal init?(url: URL) {
        self.init(url.absoluteString)
    }

    /// Whether a host is a name with a domain. The last part of an IP address has no letters, or is written as a hexadecimal number.
    private static func isPublic(_ host: String) -> Bool {
        let labels = host.split(separator: ".")
        guard labels.count > 1, let last = labels.last, host.allSatisfy({ $0.isASCII == true && ($0.isLetter == true || $0.isNumber == true || "-.".contains($0) == true) }) else {
            return false
        }
        return last.contains(where: \.isLetter) == true && last.hasPrefix("0x") == false && Self.privateDomains.contains(String(last)) == false
    }

    /// The address as people write it, for a short mention.
    internal var displayName: String {
        let text = self.url.absoluteString.dropFirst("https://".count)
        return String(text.hasSuffix("/") == true ? text.dropLast() : text)
    }
}
