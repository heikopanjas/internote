/// What became of a link the user was asked about.
internal struct LinkReport: Equatable, Sendable {
    internal enum Outcome: Equatable, Sendable {
        case read
        /// Only the beginning of a long page went to the model.
        case shortened
        case refused
        case failed
    }

    internal let request: LinkRequest
    internal let outcome: Outcome
}
