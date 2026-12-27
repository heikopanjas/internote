import Foundation

/// OpenAI's API. Its model list has every model, also those for speech and images, and doesn't say which efforts one accepts.
///
/// Checked against https://developers.openai.com/api/docs on 2026-12-27.
internal struct OpenAIAPI: ModelAPI {
    private struct Model: Decodable {
        let id: String
        let created: Int
    }

    private struct Models: Decodable {
        let data: [Model]
    }

    /// The error's names only: its message is never read, so it can't end up in the interface or a log.
    private struct Failure: Decodable {
        struct Details: Decodable {
            let type: String?
            let code: String?
        }

        let error: Details
    }

    private static let modelsAddress: StaticString = "https://api.openai.com/v1/models"
    /// Variants for something else than a conversation, and those that take many minutes for an answer.
    private static let otherUses = [
        "audio", "realtime", "live", "transcribe", "tts", "image", "search", "embedding", "instruct", "moderation", "research", "computer-use", "codex", "cyber", "-pro"
    ]
    private static let spendingLimits: Set<String> = [
        "insufficient_quota", "credit_balance_exhausted", "organization_spend_limit_exceeded", "project_spend_limit_exceeded", "api_key_spend_limit_exceeded",
        "organization_usage_limit_exceeded"
    ]

    internal let provider = ProviderID.openAI
    internal let defaultModel = "gpt-6.2-sol"

    internal func problem(withKey key: String) -> AIError? {
        return nil
    }

    internal func modelsRequest(apiKey: String) -> URLRequest {
        var request = URLRequest(address: Self.modelsAddress, timeout: Self.listTimeout)
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "authorization")
        return request
    }

    /// Newest first. A model with a date in its name is left out when the list has it without one too.
    internal func models(from data: Data) throws(AIError) -> [ModelInfo] {
        let models = try self.decode(Models.self, from: data).data.filter { Self.isForConversations($0.id) }
        let ids = Set(models.map(\.id))
        return models.filter { $0.id == Self.undated($0.id) || ids.contains(Self.undated($0.id)) == false }
            .sorted { ($0.created, $0.id) > ($1.created, $1.id) }
            .map { ModelInfo(id: $0.id, name: $0.id, efforts: Self.efforts(of: $0.id)) }
    }

    internal static func isForConversations(_ id: String) -> Bool {
        return id.prefixMatch(of: /gpt-(?:4o|4\.1|[5-9]|[1-9]\d)|o[1-9]/) != nil && Self.otherUses.contains { id.contains($0) } == false
    }

    /// The name without a date at its end, as in `gpt-5.5-2026-04-23`.
    private static func undated(_ id: String) -> String {
        return id.replacing(/-\d{4}-\d{2}-\d{2}$/, with: "")
    }

    /// As each model's page lists them. A request with an effort its model doesn't accept fails, so a model that isn't here gets none until
    /// its page was read.
    internal static func efforts(of id: String) -> [ReasoningEffort] {
        switch Self.undated(id) {
            case "gpt-6.3-astra", "gpt-6.2-sol", "gpt-6.1-sol", "gpt-6-astra":
                return [.low, .medium, .high, .extraHigh, .maximum]
            case "gpt-6.1-terra", "gpt-6-sol", "gpt-6-luna", "gpt-5.6", "gpt-5.6-sol", "gpt-5.6-terra", "gpt-5.6-luna":
                return [.off, .low, .medium, .high, .extraHigh, .maximum]
            case "gpt-5.5", "gpt-5.4", "gpt-5.4-mini", "gpt-5.2":
                return [.off, .low, .medium, .high, .extraHigh]
            default:
                return []
        }
    }

    /// A used-up credit or limit comes with the same status as too many requests, but waiting doesn't help.
    internal func error(status: Int, body: Data, retryAfter: String?) -> AIError {
        let details = (try? self.decode(Failure.self, from: body))?.error
        let isLimit = [details?.type, details?.code].contains { $0.map(Self.spendingLimits.contains) == true }
        return isLimit == true ? .usageLimitReached : AIError(status: status, retryAfter: retryAfter)
    }
}
