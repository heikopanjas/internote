import Foundation

extension URLSession: HTTPClient {
    internal func lines(for request: URLRequest) async throws -> (any AsyncSequence<Data, any Error> & Sendable, URLResponse) {
        let (bytes, response) = try await self.bytes(for: request)
        return (LineSequence(bytes: bytes), response)
    }
}
