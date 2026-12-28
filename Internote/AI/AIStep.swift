/// A finished round before the answer: what the model wanted to read, and what it got.
internal struct AIStep: Equatable, Sendable {
    internal let turn: AITurn
    /// One for each of the turn's calls, in their order.
    internal let results: [LinkResult]

    internal var answeredCalls: [(call: LinkCall, result: LinkResult)] {
        return zip(self.turn.calls, self.results).map { (call: $0, result: $1) }
    }
}
