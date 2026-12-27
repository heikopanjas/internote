import Foundation

/// Answers every request of a session with a fixed body, in two parts, instead of using the network.
final class URLProtocolStub: URLProtocol {
    static let parts = ["event: a\r\ndata: {\"text\":\"x\u{2028}", "y\"}\n\ndata: end"]

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [URLProtocolStub.self]
        return URLSession(configuration: configuration)
    }

    override static func canInit(with request: URLRequest) -> Bool {
        return true
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        return request
    }

    override func startLoading() {
        guard let url = self.request.url, let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil) else {
            return
        }
        self.client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        for part in Self.parts {
            self.client?.urlProtocol(self, didLoad: Data(part.utf8))
        }
        self.client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
