import Foundation
import Synchronization

@testable import Internote

/// Answers HTTP requests with one scripted reply and records them. It never touches the network.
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
            case .interrupted, .silent, .failure:
                throw URLError(.notConnectedToInternet)
            case .notHTTP:
                return (Data(), URLResponse(url: url, mimeType: nil, expectedContentLength: 0, textEncodingName: nil))
        }
    }

    func lines(for request: URLRequest) async throws -> (any AsyncSequence<Data, any Error> & Sendable, URLResponse) {
        switch self.reply {
            case .response, .failure, .notHTTP:
                let (data, response) = try await self.data(for: request, delegate: nil)
                return (LineSequence(bytes: ByteSequence(data: data)), response)
            case .interrupted(let body):
                let (_, response) = try await HTTPClientStub(.response("")).data(for: request, delegate: nil)
                return (LineSequence(bytes: ByteSequence(data: Data(body.utf8), error: URLError(.networkConnectionLost))), response)
            case .silent(let body):
                let (_, response) = try await HTTPClientStub(.response("")).data(for: request, delegate: nil)
                let (stream, continuation) = AsyncThrowingStream.makeStream(of: Data.self)
                for line in body.split(separator: "\n") {
                    continuation.yield(Data(line.utf8))
                }
                return (stream, response)
        }
    }
}
