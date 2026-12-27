/// A model a provider offers.
internal struct ModelInfo: Equatable, Sendable {
    internal let id: String
    /// The name shown to the user.
    internal let name: String
    /// The efforts it accepts; empty when it has none, or when they aren't known. Without a chosen one it reasons as its maker set it.
    internal let efforts: [ReasoningEffort]
}
