import Foundation
import Synchronization

@testable import Internote

/// Answers HTTP requests with one scripted reply and records them. It never touches the network.
final class HTTPClientStub: HTTPClient {
    enum Reply: Sendable {
        case response(String, status: Int = 200, headers: [String: String] = [:])
        case failure
        case notHTTP
    }

    let reply: Reply
    private let recorded = Mutex<[URLRequest]>([])

    init(_ reply: Reply) {
        self.reply = reply
    }

    var requests: [URLRequest] {
        return self.recorded.withLock { $0 }
    }

    func data(for request: URLRequest, delegate: (any URLSessionTaskDelegate)?) async throws -> (Data, URLResponse) {
        self.recorded.withLock { $0.append(request) }
        let url = request.url ?? URL(filePath: "/")
        switch self.reply {
            case .response(let body, let status, let headers):
                guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers) else {
                    throw URLError(.badServerResponse)
                }
                return (Data(body.utf8), response)
            case .failure:
                throw URLError(.notConnectedToInternet)
            case .notHTTP:
                return (Data(), URLResponse(url: url, mimeType: nil, expectedContentLength: 0, textEncodingName: nil))
        }
    }
}
