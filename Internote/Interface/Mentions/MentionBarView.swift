import AppKit

/// A note's contexts and tags, below its title or in the popup for properties.
@MainActor
internal final class MentionBarView: ChipBarView {
    /// Called with a context or a tag to take out of the note.
    internal var onRemove: (Mention) -> Void = { _ in }
    internal private(set) var mentions: [ShownMention] = []

    override internal init(inset: CGFloat, padding: CGFloat = 12, bottomPadding: CGFloat = 12) {
        super.init(inset: inset, padding: padding, bottomPadding: bottomPadding)
        self.onRemoveChip = { [weak self] index in
            if let mention = self?.mentions[index].mention {
                self?.onRemove(mention)
            }
        }
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    internal func show(_ mentions: [ShownMention]) -> Void {
        self.mentions = mentions
        self.show(
            chips: mentions.map { shown in
                let toolTip = shown.isRemovable == true ? nil : String(localized: "Set in the note’s source")
                return Chip(symbol: shown.mention.kind.symbolName, name: Mention.displayName(shown.mention.name), isRemovable: shown.isRemovable, toolTip: toolTip)
            })
    }
}
