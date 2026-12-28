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
        return try await self.logging("model list") { () throws(AIError) in
            let models = try self.api.models(from: try await self.send(request))
            return (models, "\(models.count) models")
        }
    }

    /// Asks a question and hands over the answer piece by piece. It returns nil only when the answer is complete; whatever keeps it from that
    /// is thrown, and what arrived until then is still part of an answer. Cancelling the task stops it.
    ///
    /// When the model wants to read links first, it returns what the model wrote. The next request has that among its `steps`, with what the
    /// links lead to.
    internal func answer(to query: AIQuery, after steps: [AIStep], onText: @MainActor @Sendable (String) -> Void) async throws(AIError) -> AITurn? {
        let request = self.api.answerRequest(for: query, after: steps, apiKey: try self.key())
        let name = "\(query.choice.model) with \(query.choice.effort?.rawValue ?? "its own") effort"
        return try await self.logging(name) { () throws(AIError) in
            let (turn, usage) = try await self.read(request, onText: onText)
            return (turn, "\(usage?.inputTokens ?? 0) tokens in, \(usage?.outputTokens ?? 0) out, \(turn?.calls.count ?? 0) links wanted")
        }
    }

    private func read(_ request: URLRequest, onText: @MainActor @Sendable (String) -> Void) async throws(AIError) -> (AITurn?, TokenUsage?) {
        var reader = self.api.reader()
        var hasStarted = false
        do {
            let (lines, response) = try await self.http.lines(for: request)
            guard let response = response as? HTTPURLResponse else {
                throw AIError.unusableResponse
            }
            guard response.statusCode == 200 else {
                throw self.error(response, body: try await lines.reduce(into: Data()) { $0.append($1) })
            }
            hasStarted = true
            for try await line in lines {
                guard let json = ServerSentEvent.json(in: line) else {
                    continue
                }
                switch try reader.event(from: json) {
                    case .text(let piece):
                        await onText(piece)
                    case .completed(let usage):
                        return (nil, usage)
                    case .wantsLinks(let turn, let usage):
                        return (turn, usage)
                    case .ignored:
                        continue
                }
            }
        }
        catch let error as AIError {
            throw error
        }
        catch {
            throw Task.isCancelled == true ? .stopped : hasStarted == true ? .interrupted : .networkUnavailable
        }
        // It ended without saying that the answer is complete.
        throw Task.isCancelled == true ? .stopped : .interrupted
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
            throw self.error(response, body: data)
        }
        return data
    }

    private func error(_ response: HTTPURLResponse, body: Data) -> AIError {
        return self.api.error(status: response.statusCode, body: body, retryAfter: response.value(forHTTPHeaderField: "retry-after"))
    }

    /// Runs a request and logs how it went: names, counts, and the time, never a text.
    private func logging<Answer>(_ name: String, _ request: () async throws(AIError) -> (Answer, String)) async throws(AIError) -> Answer {
        let start = ContinuousClock.now
        var result = ""
        defer {
            let entry = "\(self.provider.rawValue), \(name): \(result), \((ContinuousClock.now - start).formatted(.units(allowed: [.milliseconds])))"
            DiagnosticLog.providers.notice("\(entry, privacy: .public)")
        }
        do {
            let (answer, summary) = try await request()
            result = summary
            return answer
        }
        catch {
            result = "\(error)"
            throw error
        }
    }
}
