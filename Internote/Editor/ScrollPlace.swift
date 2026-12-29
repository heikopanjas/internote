import Foundation

/// How far a text is scrolled, in a way that stays right with another width or font: by the first line on the screen.
internal struct ScrollPlace: Equatable {
    /// Where the line's paragraph starts in the text.
    internal let line: Int
    /// The part of the paragraph's height that is above the edge.
    internal var part: CGFloat = 0
}
