import Foundation

/// The space a heading wants above and below it, in points: the value of `NoteStyler.headingSpaceAttribute` on its line. Blank lines beside
/// the heading are part of it, so notes with and without them look alike.
internal struct HeadingSpace: Hashable {
    internal let above: CGFloat
    internal let below: CGFloat

    /// How much larger the space above is than the one below, at least, so a heading belongs to the text after it.
    private static let ratio: CGFloat = 1.25

    /// The space to add below: none when a blank line gives enough.
    internal func below(isBlankLineBelow: Bool) -> CGFloat {
        return isBlankLineBelow == true ? 0 : self.below
    }

    /// The space to add above, next to what is there already: `blankLines` of the height `lineHeight`, and the space below the text before.
    /// A heading right after another one belongs to it and stays closer.
    internal func above(blankLines: Int, lineHeight: CGFloat, spaceBefore: CGFloat, isBlankLineBelow: Bool, isAfterHeading: Bool) -> CGFloat {
        let least = (isBlankLineBelow == true ? lineHeight : self.below) * Self.ratio
        let wanted = isAfterHeading == true ? self.above / 2 : self.above
        return max(max(wanted, least) - CGFloat(blankLines) * lineHeight - spaceBefore, 0)
    }
}
