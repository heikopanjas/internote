import Foundation

/// Loads web pages. `URLSession` is the live loader.
internal protocol WebLoading: Sendable {
    /// Loads what an address leads to, up to `limit` bytes. It follows redirects only to addresses that are a ``WebAddress`` themselves; at any
    /// other the redirect is the response.
    func load(_ address: WebAddress, limit: Int) async throws -> (data: Data, response: URLResponse)
}
