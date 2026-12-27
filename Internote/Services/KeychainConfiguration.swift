/// Identifies the keychain item that holds a provider's API key. These values appear nowhere else.
internal struct KeychainConfiguration: Equatable, Sendable {
    internal static let claudeAPIKey = KeychainConfiguration(account: "claude-api-key", label: "Internote Claude API Key")
    internal static let openAIAPIKey = KeychainConfiguration(account: "openai-api-key", label: "Internote OpenAI API Key")

    internal static let service = "com.panjas.internote"
    /// The entitlement `keychain-access-groups` allows it, so every signed build reads the same items without asking.
    internal static let accessGroup = "8J2G689FCZ.com.panjas.internote"

    internal let account: String
    /// The name the item has in Keychain Access.
    internal let label: String
}
