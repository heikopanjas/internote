/// Which model answers, and how much it reasons.
internal struct ModelChoice: Equatable, Sendable {
    /// Until the user chooses another one.
    internal static let standard = ModelChoice(provider: .claude, model: ClaudeAPI().defaultModel)

    internal let provider: ProviderID
    internal let model: String
    /// Nil leaves it to the model.
    internal var effort: ReasoningEffort?
}
