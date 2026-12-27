extension ProviderID {
    internal var api: any ModelAPI {
        switch self {
            case .claude:
                return ClaudeAPI()
            case .openAI:
                return OpenAIAPI()
        }
    }
}
