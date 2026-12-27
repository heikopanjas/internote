import Foundation

/// Sends HTTP requests. `URLSession` is the live client.
internal protocol HTTPClient: Sendable {
    func data(for request: URLRequest, delegate: (any URLSessionTaskDelegate)?) async throws -> (Data, URLResponse)

    /// Sends a request and returns as soon as the response starts, with the lines of its body as they arrive.
    func lines(for request: URLRequest) async throws -> (any AsyncSequence<Data, any Error> & Sendable, URLResponse)
}
