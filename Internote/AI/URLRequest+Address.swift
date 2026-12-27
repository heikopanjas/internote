import Foundation

extension URLRequest {
    /// A request to an address written in the code, whose answer is never taken from or written to a cache.
    internal init(address: StaticString, timeout: TimeInterval) {
        self.init(url: URL(filePath: "/"), cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: timeout)
        self.url = URL(string: "\(address)")
    }
}
