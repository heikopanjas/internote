import Foundation

extension URLRequest {
    /// A request to an address written in the code, whose answer is never taken from or written to a cache.
    internal init(address: StaticString, timeout: TimeInterval) {
        self.init(url: URL(filePath: "/"), cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: timeout)
        self.url = URL(string: "\(address)")
    }

    /// Makes it a POST request with a body in JSON, in which the names have underscores as both providers write them.
    internal mutating func setBody(_ body: some Encodable) -> Void {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.outputFormatting = [.withoutEscapingSlashes, .sortedKeys]
        self.httpMethod = "POST"
        self.setValue("application/json", forHTTPHeaderField: "content-type")
        // Texts and numbers can always be encoded.
        self.httpBody = try? encoder.encode(body)
    }
}
