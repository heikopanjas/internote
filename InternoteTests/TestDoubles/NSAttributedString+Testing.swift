import AppKit

@testable import Internote

extension NSAttributedString {
    /// Whether both texts look the same and hide the same markup. Each piece of hidden markup is an object of its own, so
    /// `isEqual(to:)` finds two styled texts different.
    @MainActor
    func looksLike(_ other: NSAttributedString) -> Bool {
        let copies = [self, other].map { text -> NSAttributedString in
            let copy = NSMutableAttributedString(attributedString: text)
            text.enumerateAttribute(NoteStyler.hiddenMarkerAttribute, in: NSRange(location: 0, length: text.length)) { value, range, _ in
                if let markup = value as? HiddenMarkup {
                    copy.addAttribute(NoteStyler.hiddenMarkerAttribute, value: "\(markup.kind) \(markup.opening == nil)", range: range)
                }
            }
            return copy
        }
        return copies[0].isEqual(to: copies[1])
    }
}
