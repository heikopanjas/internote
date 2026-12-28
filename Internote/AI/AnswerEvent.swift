/// What one event of an answer's stream means. Failures are thrown instead.
internal enum AnswerEvent: Equatable, Sendable {
    /// The next piece of the answer.
    case text(String)
    /// The answer is complete. Without this, however a stream ends, it was cut off.
    case completed(TokenUsage?)
    /// The model wants to read links before it goes on.
    case wantsLinks(AITurn, TokenUsage?)
    /// Anything else, such as reasoning, signs of life, and kinds of events added later.
    case ignored
}
