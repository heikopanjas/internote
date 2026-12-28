/// What happens to an answer while it arrives.
internal enum AIProgress: Equatable, Sendable {
    /// The next piece of the answer.
    case text(String)
    /// What arrived until now isn't part of the answer: the model only said that it wants to read something first.
    case discarded
}
