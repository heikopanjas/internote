/// A context or a tag in the panel above a note's text.
internal struct ShownMention: Equatable, Sendable {
    internal let mention: Mention
    /// Whether it is one of the note's file tags. A `#+CATEGORY:` and the tags of a heading are changed in the source.
    internal let isRemovable: Bool

    /// The contexts, then the tags, each once ignoring case, in the first spelling; removable when any of them is.
    internal static func unique(_ shown: [ShownMention]) -> [ShownMention] {
        return Mention.Kind.allCases.flatMap { kind in
            let ofKind = shown.filter { $0.mention.kind == kind }
            return Mention.unique(ofKind.map(\.mention.name)).map { name in
                let mention = Mention(kind: kind, name: name)
                return ShownMention(mention: mention, isRemovable: ofKind.contains { $0.isRemovable == true && $0.mention.isSame(as: mention) })
            }
        }
    }
}
