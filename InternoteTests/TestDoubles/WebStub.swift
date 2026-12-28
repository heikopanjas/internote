import Foundation
import Synchronization

@testable import Internote

/// Answers with pages by their address, and records what was asked for. Any other address can't be reached.
final class WebStub: WebLoading {
    struct Page: Sendable {
        var body: Data
        var type: String? = "text/html"
        var encoding: String?
        var status = 200
        /// Where redirects led.
        var url: String?
    }

    let pages: [String: Page]
    private let recorded = Mutex<[String]>([])

    init(_ pages: [String: Page] = [:]) {
        self.pages = pages
    }

    convenience init(html: [String: String]) {
        self.init(html.mapValues { Page(body: Data($0.utf8)) })
    }

    var loaded: [String] {
        return self.recorded.withLock { $0 }
    }

    func load(_ address: WebAddress, limit: Int) async throws -> (data: Data, response: URLResponse) {
        let name = address.url.absoluteString
        self.recorded.withLock { $0.append(name) }
        guard let page = self.pages[name], let url = URL(string: page.url ?? name) else {
            throw URLError(.cannotFindHost)
        }
        let type = page.type.map { type in type + (page.encoding.map { "; charset=\($0)" } ?? "") }
        guard let response = HTTPURLResponse(url: url, statusCode: page.status, httpVersion: nil, headerFields: type.map { ["content-type": $0] }) else {
            throw URLError(.badServerResponse)
        }
        return (page.body.prefix(limit), response)
    }
}
