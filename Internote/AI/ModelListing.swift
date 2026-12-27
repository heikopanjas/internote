/// Lists the models of a provider for the stored API key.
internal protocol ModelListing: Sendable {
    var provider: ProviderID { get }
    var defaultModel: String { get }

    func models() async throws(AIError) -> [ModelInfo]
}
