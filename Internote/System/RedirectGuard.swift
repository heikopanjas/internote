import Foundation

/// Follows a redirect only to where a page may be loaded from, so no page can lead the app into the user's own network.
internal final class RedirectGuard: NSObject, URLSessionTaskDelegate {
    /// Where redirects have to stay; nil for the whole public web.
    private let websites: [WebDomain]?

    internal init(websites: [WebDomain]?) {
        self.websites = websites
        super.init()
    }

    internal func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest
    ) async -> URLRequest? {
        guard let address = request.url.flatMap(WebAddress.init(url:)), self.websites?.contains(where: { $0.covers(address) }) != false else {
            return nil
        }
        var request = request
        request.url = address.url
        return request
    }
}
