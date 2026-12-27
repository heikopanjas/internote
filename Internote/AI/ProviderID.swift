/// A company whose models answer AI queries. Settings list them in case order.
internal enum ProviderID: String, CaseIterable, Sendable {
    case claude
    case openAI = "openai"

    /// A name, the same in every language.
    internal var displayName: String {
        switch self {
            case .claude:
                return "Claude"
            case .openAI:
                return "OpenAI"
        }
    }

    /// Where its API key is.
    internal var keychain: KeychainConfiguration {
        switch self {
            case .claude:
                return .claudeAPIKey
            case .openAI:
                return .openAIAPIKey
        }
    }
}
