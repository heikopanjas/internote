/// Lets a model read links until it can answer: it asks for one, Internote reads it, and the model goes on with what it got.
@MainActor
internal struct AIAgent {
    /// The most requests for one question. Each one sends everything before it again.
    internal static let maximumRequests = 12

    internal let client: ProviderClient
    /// Reads a link, or says why it can't be read.
    internal let read: (LinkCall) async -> LinkResult

    /// Asks a question and hands over the answer piece by piece. It returns only when the answer is complete, like
    /// `ProviderClient.answer(to:after:onText:)`.
    internal func answer(to query: AIQuery, onProgress: @escaping @MainActor @Sendable (AIProgress) -> Void) async throws(AIError) -> Void {
        var steps: [AIStep] = []
        while let turn = try await self.client.answer(to: query, after: steps, onText: { onProgress(.text($0)) }) {
            guard steps.count + 1 < Self.maximumRequests else {
                throw AIError.tooManyLinks
            }
            onProgress(.discarded)
            var results: [LinkResult] = []
            for call in turn.calls {
                results.append(await self.read(call))
                guard Task.isCancelled == false else {
                    throw AIError.stopped
                }
            }
            steps.append(AIStep(turn: turn, results: results))
        }
    }
}
