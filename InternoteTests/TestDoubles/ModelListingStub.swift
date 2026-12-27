import Synchronization

@testable import Internote

/// Lists scripted models, or fails, for one provider: the first result first, and the last one from then on.
final class ModelListingStub: ModelListing {
    let provider: ProviderID
    let defaultModel: String
    /// Runs before each answer with its number, so a test can let answers overtake each other.
    let willAnswer: @Sendable (Int) async -> Void
    private let state: Mutex<(results: [Result<[ModelInfo], AIError>], count: Int)>

    init(_ provider: ProviderID, _ results: Result<[ModelInfo], AIError>..., defaultModel: String = "standard", willAnswer: @escaping @Sendable (Int) async -> Void = { _ in }) {
        self.provider = provider
        self.defaultModel = defaultModel
        self.willAnswer = willAnswer
        self.state = Mutex((results: results, count: 0))
    }

    func models() async throws(AIError) -> [ModelInfo] {
        let (result, number) = self.state.withLock { state in
            state.count += 1
            return (state.results[min(state.count, state.results.count) - 1], state.count)
        }
        await self.willAnswer(number)
        return try result.get()
    }
}
