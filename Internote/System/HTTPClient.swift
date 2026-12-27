import Foundation

/// Sends HTTP requests. `URLSession` is the live client.
internal protocol HTTPClient: Sendable {
    func data(for request: URLRequest, delegate: (any URLSessionTaskDelegate)?) async throws -> (Data, URLResponse)
}
