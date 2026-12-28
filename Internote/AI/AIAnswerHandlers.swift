/// What the interface does while a question is answered.
@MainActor
internal struct AIAnswerHandlers {
    internal var onProgress: @MainActor @Sendable (AIProgress) -> Void = { _ in }
    /// Asks the user whether a link may be read.
    internal var allows: @MainActor (LinkRequest) async -> Bool = { _ in false }
    /// Called when a link is allowed and about to be read.
    internal var onReading: @MainActor (LinkRequest) -> Void = { _ in }
    /// Called for each link the user was asked about, once it was read or not.
    internal var onReport: @MainActor (LinkReport) -> Void = { _ in }
}
