import Foundation
import Synchronization

@testable import Internote

/// Answers HTTP requests with scripted replies, the last one again and again, and records them. It never touches the network.
final class HTTPClientStub: HTTPClient {
    enum Reply: Sendable {
        case response(String, status: Int = 200, headers: [String: String] = [:])
        /// A successful response whose connection breaks after this.
        case interrupted(String)
        /// A successful response that says no more after this, until it is cancelled.
        case silent(String)
        case failure
        case notHTTP
    }

    let replies: [Reply]
    private let recorded = Mutex<[URLRequest]>([])

    init(_ reply: Reply, _ more: Reply...) {
        self.replies = [reply] + more
    }

    var requests: [URLRequest] {
        return self.recorded.withLock { $0 }
    }

    /// Records a request and gives the reply for it.
    private func reply(to request: URLRequest) -> Reply {
        let count = self.recorded.withLock { requests in
            requests.append(request)
            return requests.count
        }
        return self.replies[min(count, self.replies.count) - 1]
    }

    private static func answer(_ request: URLRequest, with reply: Reply) throws -> (Data, URLResponse) {
        let url = request.url ?? URL(filePath: "/")
        switch reply {
            case .response(let body, let status, let headers):
                guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers) else {
                    throw URLError(.badServerResponse)
                }
                return (Data(body.utf8), response)
            case .interrupted, .silent, .failure:
                throw URLError(.notConnectedToInternet)
            case .notHTTP:
                return (Data(), URLResponse(url: url, mimeType: nil, expectedContentLength: 0, textEncodingName: nil))
        }
    }

    func data(for request: URLRequest, delegate: (any URLSessionTaskDelegate)?) async throws -> (Data, URLResponse) {
        return try Self.answer(request, with: self.reply(to: request))
    }

    func lines(for request: URLRequest) async throws -> (any AsyncSequence<Data, any Error> & Sendable, URLResponse) {
        let reply = self.reply(to: request)
        switch reply {
            case .response, .failure, .notHTTP:
                let (data, response) = try Self.answer(request, with: reply)
                return (LineSequence(bytes: ByteSequence(data: data)), response)
            case .interrupted(let body):
                let (_, response) = try Self.answer(request, with: .response(""))
                return (LineSequence(bytes: ByteSequence(data: Data(body.utf8), error: URLError(.networkConnectionLost))), response)
            case .silent(let body):
                let (_, response) = try Self.answer(request, with: .response(""))
                let (stream, continuation) = AsyncThrowingStream.makeStream(of: Data.self)
                for line in body.split(separator: "\n") {
                    continuation.yield(Data(line.utf8))
                }
                return (stream, response)
        }
    }
}
