import AppKit

@MainActor
extension NSAttributedString {
    /// The characters `NoteStyler` hid. A text that is only read doesn't need them, and searching or copying it would find them.
    internal var hiddenMarkup: IndexSet {
        var hidden = IndexSet()
        self.enumerateAttribute(NoteStyler.hiddenMarkerAttribute, in: NSRange(location: 0, length: self.length)) { value, range, _ in
            if value != nil {
                hidden.insert(integersIn: range.location ..< range.upperBound)
            }
        }
        return hidden
    }
}
