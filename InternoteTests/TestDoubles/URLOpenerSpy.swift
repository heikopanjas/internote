import Foundation

@testable import Internote

/// Records opened URLs instead of opening them.
@MainActor
final class URLOpenerSpy: URLOpening {
    private(set) var opened: [URL] = []

    func open(_ url: URL) -> Bool {
        self.opened.append(url)
        return true
    }
}
