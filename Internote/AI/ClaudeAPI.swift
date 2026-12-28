import Foundation

/// Anthropic's API. Its model list also says which efforts each model accepts.
///
/// Checked against https://platform.claude.com/docs/en/api/models/list on 2026-12-27, and for links against
/// https://platform.claude.com/docs/en/agents-and-tools/tool-use/handle-tool-calls on 2026-12-28.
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
        struct Output: Encodable {
            let effort: String
        }

        let model: String
        /// The most any answer may be, reasoning included. Every current model can write this much.
        let maxTokens: Int
        let stream: Bool
        let system: String
        let messages: [JSONValue]
        let tools: [JSONValue]?
        /// Lets every request but the first read what came before from Anthropic's cache, for a small part of its price.
        let cacheControl: JSONValue?
        /// Nothing about reasoning is sent but a chosen effort: each model has its own way, and a wrong setting fails the request.
        let outputConfig: Output?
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

    internal func answerRequest(for query: AIQuery, after steps: [AIStep], apiKey: String) -> URLRequest {
        var request = Self.request(to: Self.answerAddress, timeout: Self.answerTimeout, apiKey: apiKey)
        let effort = query.choice.effort.map { AnswerBody.Output(effort: $0.rawValue) }
        let messages = [["role": "user", "content": .string(query.input)]] + steps.flatMap(Self.messages(for:))
        let body = AnswerBody(
            model: query.choice.model, maxTokens: 64_000, stream: true, system: query.instructions, messages: messages, tools: query.canReadLinks == true ? [Self.tool] : nil,
            cacheControl: query.canReadLinks == true ? ["type": "ephemeral"] : nil, outputConfig: effort)
        request.setBody(body)
        return request
    }

    private static let tool: JSONValue = ["name": .string(LinkTool.name), "description": .string(LinkTool.description), "input_schema": LinkTool.schema]

    /// What the model wrote, and one message with all the results, as the API wants them.
    private static func messages(for step: AIStep) -> [JSONValue] {
        let results = step.answeredCalls.map { call, result -> JSONValue in
            return ["type": "tool_result", "tool_use_id": .string(call.id), "content": .string(result.text), "is_error": .bool(result.isError)]
        }
        return [["role": "assistant", "content": .array(step.turn.items)], ["role": "user", "content": .array(results)]]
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

    internal func reader() -> any AnswerReader {
        return ClaudeAnswerReader(api: self)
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
