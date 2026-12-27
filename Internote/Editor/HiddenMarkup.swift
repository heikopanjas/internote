import Foundation

/// A piece of org markup the text hides: the value of `NoteStyler.hiddenMarkerAttribute` on its characters.
///
/// Emphasis and links have two pieces, around what they mark; the closing one knows the opening one. Each piece is an object of
/// its own, so markup right beside other markup stays apart.
internal final class HiddenMarkup: NSObject {
    internal enum Kind {
        /// A heading's stars and the space after them.
        case heading
        /// `/`, `*`, `_`, `+`, `=`, or `~` on one side of the text it marks.
        case emphasis
        /// `[[target][` or `[[`, and `]]`.
        case link
        /// The bullet before a drawn checkbox, with the space after it.
        case bullet
        /// The rest of a checkbox after its first character, which shows the drawn one.
        case checkbox
    }

    internal let kind: Kind
    /// The opening piece when this is the closing one.
    internal let opening: HiddenMarkup?

    internal init(kind: Kind, opening: HiddenMarkup? = nil) {
        self.kind = kind
        self.opening = opening
    }
}
