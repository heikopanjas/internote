import Foundation
import Synchronization

@testable import Internote

/// A small web for a session: `/start?to=…` redirects there, and any other path has a body of 1,000 bytes. It never touches the network.
final class WebProtocolStub: URLProtocol {
    private static let recorded = Mutex<[URLRequest]>([])

    /// The requests to one host, so tests that run at the same time don't see each other's.
    static func requests(to host: String) -> [URLRequest] {
        return Self.recorded.withLock { $0.filter { $0.url?.host() == host } }
    }

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.webPages
        configuration.protocolClasses = [WebProtocolStub.self]
        return URLSession(configuration: configuration)
    }

    override static func canInit(with request: URLRequest) -> Bool {
        return true
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        return request
    }

    override func startLoading() {
        let request = self.request
        Self.recorded.withLock { $0.append(request) }
        guard let url = request.url else {
            return
        }
        let target = url.path() == "/start" ? URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value.flatMap(URL.init(string:)) : nil
        let headers = ["content-type": "text/plain", "set-cookie": "visitor=1; path=/"].merging(target.map { ["location": $0.absoluteString] } ?? [:]) { $1 }
        guard let response = HTTPURLResponse(url: url, statusCode: target == nil ? 200 : 302, httpVersion: "HTTP/1.1", headerFields: headers) else {
            return
        }
        if let target = target {
            self.client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: target), redirectResponse: response)
        }
        self.client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        self.client?.urlProtocol(self, didLoad: Data(repeating: UInt8(ascii: "x"), count: 1_000))
        self.client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
