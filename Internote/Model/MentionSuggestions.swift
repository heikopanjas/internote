/// The contexts and tags the notes have, for the mention picker.
internal struct MentionSuggestions: Equatable, Sendable {
    internal var contexts: [String] = []
    internal var tags: [String] = []

    internal func names(_ kind: Mention.Kind) -> [String] {
        switch kind {
            case .context:
                return self.contexts
            case .tag:
                return self.tags
        }
    }
}
