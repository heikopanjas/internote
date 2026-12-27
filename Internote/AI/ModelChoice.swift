/// Which model answers, and how much it reasons.
internal struct ModelChoice: Equatable, Sendable {
    /// Until the user chooses another one.
    internal static let standard = ModelChoice(provider: .claude, model: ClaudeAPI().defaultModel)

    internal let provider: ProviderID
    internal let model: String
    /// Nil leaves it to the model.
    internal var effort: ReasoningEffort?
}

extension ModelChoice {
    /// Reads a stored model, such as `openai:gpt-model`. The model's name may have colons itself.
    internal init?(stored: String, effort: ReasoningEffort?) {
        let parts = stored.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, let provider = ProviderID(rawValue: parts[0]) else {
            return nil
        }
        self.init(provider: provider, model: parts[1], effort: effort)
    }

    /// The model as it is stored; the effort is stored on its own.
    internal var stored: String {
        return "\(self.provider.rawValue):\(self.model)"
    }
}
