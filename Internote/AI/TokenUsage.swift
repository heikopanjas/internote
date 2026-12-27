/// How many tokens an answer took. Every count is optional, so a missing one never fails an answer.
internal struct TokenUsage: Decodable, Equatable, Sendable {
    internal let inputTokens: Int?
    /// Those for reasoning included.
    internal let outputTokens: Int?
}
