import Foundation

/// Anthropic's API. Its model list also says which efforts each model accepts.
///
/// Checked against https://platform.claude.com/docs/en/api/models/list on 2026-12-27.
internal struct ClaudeAPI: ModelAPI {
    private struct Support: Decodable {
        let supported: Bool
    }

    private struct Capabilities: Decodable {
        /// By level. Levels that aren't known here are left out.
        let effort: [String: Level]?
    }

    private struct Level: Decodable {
        let isSupported: Bool

        /// Next to the levels, which are objects, there is a plain `true` that isn't one.
        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            self.isSupported = (try? container.decode(Support.self))?.supported == true
        }
    }

    private struct Model: Decodable {
        let id: String
        let displayName: String
        let capabilities: Capabilities?
    }

    private struct Models: Decodable {
        let data: [Model]
    }

    /// The error's type only: its message is never read, so it can't end up in the interface or a log.
    private struct Failure: Decodable {
        struct Details: Decodable {
            let type: String
        }

        let error: Details
    }

    private struct AnswerBody: Encodable {
        struct Message: Encodable {
            let role: String
            let content: String
        }

        struct Output: Encodable {
            let effort: String
        }

        let model: String
        /// The most any answer may be, reasoning included. Every current model can write this much.
        let maxTokens: Int
        let stream: Bool
        let system: String
        let messages: [Message]
        /// Nothing about reasoning is sent but a chosen effort: each model has its own way, and a wrong setting fails the request.
        let outputConfig: Output?
    }

    /// The parts of a stream's event that matter here. Which of them it has depends on its type.
    private struct Event: Decodable {
        struct Delta: Decodable {
            let type: String?
            let text: String?
            let stopReason: String?
        }

        let type: String
        let delta: Delta?
        let usage: TokenUsage?
    }

    private static let answerAddress: StaticString = "https://api.anthropic.com/v1/messages"
    private static let modelsAddress: StaticString = "https://api.anthropic.com/v1/models?limit=1000"
    private static let version = "2026-10-21"
    private static let subscriptionTokenPrefix = "sk-ant-oat"

    internal let provider = ProviderID.claude
    /// Unlike Opus 5.6 it doesn't require Anthropic to keep what is sent for 30 days, which matters for notes.
    internal let defaultModel = "claude-sonnet-5-6"

    /// The tokens of a Claude subscription look like keys, but the API refuses them.
    internal func problem(withKey key: String) -> AIError? {
        return key.hasPrefix(Self.subscriptionTokenPrefix) == true ? .subscriptionTokenNotSupported : nil
    }

    internal func modelsRequest(apiKey: String) -> URLRequest {
        return Self.request(to: Self.modelsAddress, timeout: Self.listTimeout, apiKey: apiKey)
    }

    internal func answerRequest(for query: AIQuery, apiKey: String) -> URLRequest {
        var request = Self.request(to: Self.answerAddress, timeout: Self.answerTimeout, apiKey: apiKey)
        let effort = query.choice.effort.map { AnswerBody.Output(effort: $0.rawValue) }
        let message = AnswerBody.Message(role: "user", content: query.input)
        request.setBody(AnswerBody(model: query.choice.model, maxTokens: 64_000, stream: true, system: AIQuery.instructions, messages: [message], outputConfig: effort))
        return request
    }

    private static func request(to address: StaticString, timeout: TimeInterval, apiKey: String) -> URLRequest {
        var request = URLRequest(address: address, timeout: timeout)
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(Self.version, forHTTPHeaderField: "anthropic-version")
        return request
    }

    /// Newest first, as the list comes.
    internal func models(from data: Data) throws(AIError) -> [ModelInfo] {
        return try self.decode(Models.self, from: data).data.map { model in
            let levels = model.capabilities?.effort ?? [:]
            return ModelInfo(id: model.id, name: model.displayName, efforts: ReasoningEffort.allCases.filter { levels[$0.rawValue]?.isSupported == true })
        }
    }

    internal func event(from data: Data) throws(AIError) -> AnswerEvent {
        let event = try self.decode(Event.self, from: data)
        switch event.type {
            case "content_block_delta":
                // Reasoning comes in deltas of other kinds.
                return event.delta?.type == "text_delta" ? .text(event.delta?.text ?? "") : .ignored
            case "message_delta":
                return try event.delta?.stopReason.map { reason throws(AIError) in try Self.end(for: reason, usage: event.usage) } ?? .ignored
            case "error":
                // The response started with status 200, so an error of an unknown type counts as the server's.
                throw self.error(status: 500, body: data, retryAfter: nil)
            default:
                return .ignored
        }
    }

    private static func end(for stopReason: String, usage: TokenUsage?) throws(AIError) -> AnswerEvent {
        switch stopReason {
            case "end_turn", "stop_sequence":
                return .completed(usage)
            case "refusal":
                throw AIError.refused
            case "max_tokens", "model_context_window_exceeded":
                throw AIError.answerCutOff
            default:
                throw AIError.unusableResponse
        }
    }

    internal func error(status: Int, body: Data, retryAfter: String?) -> AIError {
        switch (try? self.decode(Failure.self, from: body))?.error.type {
            case "authentication_error":
                return .rejectedAPIKey
            case "permission_error":
                return .notAllowed
            case "rate_limit_error":
                return .rateLimited(retryAfter: retryAfter.flatMap(Int.init))
            case "billing_error":
                return .usageLimitReached
            case "overloaded_error", "api_error", "timeout_error":
                return .temporarilyUnavailable
            default:
                return AIError(status: status, retryAfter: retryAfter)
        }
    }
}
