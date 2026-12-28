/// A model's part of a conversation that ends with links it wants to read.
internal struct AITurn: Equatable, Sendable {
    /// Everything the model wrote, its reasoning included, as the provider sent it. It has to go back unchanged, or the request fails.
    internal let items: [JSONValue]
    internal let calls: [LinkCall]
}
