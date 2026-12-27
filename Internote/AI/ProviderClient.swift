import Foundation

/// Talks to one provider with the API key from the keychain, which is read anew for every request and never kept.
internal struct ProviderClient: ModelListing {
    internal let api: any ModelAPI
    internal let keychain: KeychainStore
    internal let http: any HTTPClient

    internal var provider: ProviderID {
        return self.api.provider
    }

    internal var defaultModel: String {
        return self.api.defaultModel
    }

    internal func models() async throws(AIError) -> [ModelInfo] {
        let request = self.api.modelsRequest(apiKey: try self.key())
        let start = ContinuousClock.now
        do {
            let models = try self.api.models(from: try await self.send(request))
            self.log("\(models.count) models", since: start)
            return models
        }
        catch {
            self.log("\(error)", since: start)
            throw error
        }
    }

    private func key() throws(AIError) -> String {
        let key: String?
        do {
            key = try self.keychain.readKey()
        }
        catch {
            throw AIError.keychainUnavailable
        }
        guard let key = key, key.isEmpty == false else {
            throw AIError.missingAPIKey
        }
        if let problem = self.api.problem(withKey: key) {
            throw problem
        }
        return key
    }

    private func send(_ request: URLRequest) async throws(AIError) -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await self.http.data(for: request, delegate: nil)
        }
        catch {
            throw AIError.networkUnavailable
        }
        guard let response = response as? HTTPURLResponse else {
            throw AIError.unusableResponse
        }
        guard response.statusCode == 200 else {
            throw self.api.error(status: response.statusCode, body: data, retryAfter: response.value(forHTTPHeaderField: "retry-after"))
        }
        return data
    }

    private func log(_ result: String, since start: ContinuousClock.Instant) -> Void {
        let entry = "\(self.provider.rawValue) model list: \(result), \((ContinuousClock.now - start).formatted(.units(allowed: [.milliseconds])))"
        DiagnosticLog.providers.notice("\(entry, privacy: .public)")
    }
}
