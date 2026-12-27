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
        var request = URLRequest(address: Self.modelsAddress, timeout: Self.listTimeout)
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

    internal func error(status: Int, body: Data, retryAfter: String?) -> AIError {
        switch (try? self.decode(Failure.self, from: body))?.error.type {
            case "authentication_error":
                return .rejectedAPIKey
            case "permission_error":
                return .notAllowed
            case "billing_error":
                return .usageLimitReached
            case "overloaded_error", "api_error", "timeout_error":
                return .temporarilyUnavailable
            default:
                return AIError(status: status, retryAfter: retryAfter)
        }
    }
}
