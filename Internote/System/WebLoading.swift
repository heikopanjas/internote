import Foundation

/// Loads web pages. `URLSession` is the live loader.
internal protocol WebLoading: Sendable {
    /// Loads what an address leads to, up to `limit` bytes. It follows redirects only to addresses that are a ``WebAddress`` themselves, and,
    /// when there are `websites`, only on these; at any other the redirect is the response, and nobody there was contacted.
    func load(_ address: WebAddress, within websites: [WebDomain]?, limit: Int) async throws -> (data: Data, response: URLResponse)
}
