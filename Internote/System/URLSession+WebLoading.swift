import Foundation

extension URLSession: WebLoading {
    @concurrent
    internal func load(_ address: WebAddress, within websites: [WebDomain]?, limit: Int) async throws -> (data: Data, response: URLResponse) {
        var request = URLRequest(url: address.url)
        request.setValue("text/html, application/xhtml+xml, text/plain, text/markdown, application/json;q=0.9", forHTTPHeaderField: "accept")
        let (bytes, response) = try await self.bytes(for: request, delegate: RedirectGuard(websites: websites))
        // Whatever is left of a longer page isn't loaded.
        defer { bytes.task.cancel() }
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
            if data.count == limit {
                break
            }
        }
        return (data, response)
    }
}
