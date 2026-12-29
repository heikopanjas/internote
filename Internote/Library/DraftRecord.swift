/// The draft of a new note on disk, until it is saved as a note.
internal struct DraftRecord: Codable, Equatable, Sendable {
    internal let title: String
    internal let text: String
    /// The contexts and tags as org writes them.
    internal let tags: [String]
    internal let sharing: String?

    internal init(_ draft: CaptureDraft) {
        self.title = draft.title
        self.text = draft.body
        self.tags = draft.mentions.map(\.orgTag)
        self.sharing = draft.sharing?.rawValue
    }

    /// A sharing that isn't known counts as private, as in a note.
    internal var draft: CaptureDraft {
        let sharing = self.sharing.map { NoteSharing(rawValue: $0) ?? .private }
        return CaptureDraft(title: self.title, text: self.text, mentions: self.tags.map(Mention.init(orgTag:)), sharing: sharing)
    }
}
