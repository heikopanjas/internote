/// What became of a link a model asked for.
internal struct LinkReport: Equatable, Sendable {
    internal enum Outcome: Equatable, Sendable {
        case read
        /// Only the beginning of a long page went to the model.
        case shortened
        case refused
        /// The note is private, so the user wasn't even asked.
        case withheld
        case failed
    }

    internal let request: LinkRequest
    internal let outcome: Outcome
}
