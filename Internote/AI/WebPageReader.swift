import Foundation

/// Reads web pages for a model.
internal struct WebPageReader: Sendable {
    /// The most bytes loaded of a page.
    internal static let maximumSize = 2_000_000

    internal let web: any WebLoading

    /// The text of a page, up to `limit` characters. With `websites` it isn't followed to any other.
    @concurrent
    internal func page(at address: WebAddress, within websites: [WebDomain]? = nil, limit: Int) async throws(WebPageError) -> WebPage {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await self.web.load(address, within: websites, limit: Self.maximumSize)
        }
        catch {
            throw WebPageError.unreachable
        }
        // After a redirect the page's own links start at its new address.
        guard let response = response as? HTTPURLResponse, let place = response.url.flatMap(WebAddress.init(url:)) else {
            throw WebPageError.unreachable
        }
        guard response.statusCode == 200 else {
            guard (300 ..< 400).contains(response.statusCode) == true else {
                throw WebPageError.status(response.statusCode)
            }
            let target = response.value(forHTTPHeaderField: "location").flatMap { URL(string: $0, relativeTo: place.url) }
            throw WebPageError.redirected(to: target.flatMap { WebAddress(url: $0.absoluteURL) })
        }
        let (title, text) = try Self.text(of: data, response, at: place)
        guard text.isEmpty == false else {
            throw WebPageError.noText
        }
        return WebPage(address: place, title: title, text: String(text.prefix(limit)), isShortened: data.count >= Self.maximumSize || text.count > limit)
    }

    private static func text(of data: Data, _ response: URLResponse, at address: WebAddress) throws(WebPageError) -> (title: String, text: String) {
        guard let type = response.mimeType?.lowercased() else {
            throw WebPageError.unsupportedType
        }
        switch type {
            case "text/html", "application/xhtml+xml":
                let page = HTMLText(data, encoding: response.textEncodingName, address: address)
                return (page.title, page.text)
            case _ where type.hasPrefix("text/") == true || type == "application/json" || type.hasSuffix("+json") == true:
                return ("", Self.plainText(data, encoding: response.textEncodingName).trimmingCharacters(in: .whitespacesAndNewlines))
            default:
                throw WebPageError.unsupportedType
        }
    }

    private static func plainText(_ data: Data, encoding name: String?) -> String {
        let encoding = name.map { CFStringConvertIANACharSetNameToEncoding($0 as CFString) } ?? kCFStringEncodingInvalidId
        let known = encoding == kCFStringEncodingInvalidId ? nil : String(data: data, encoding: String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(encoding)))
        return known ?? String(decoding: data, as: UTF8.self)
    }
}
