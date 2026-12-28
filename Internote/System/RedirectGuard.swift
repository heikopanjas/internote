import Foundation

/// Follows a redirect only to where a page may be loaded from, so no page can lead the app into the user's own network.
internal final class RedirectGuard: NSObject, URLSessionTaskDelegate {
    internal func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest
    ) async -> URLRequest? {
        guard let address = request.url.flatMap(WebAddress.init(url:)) else {
            return nil
        }
        var request = request
        request.url = address.url
        return request
    }
}
