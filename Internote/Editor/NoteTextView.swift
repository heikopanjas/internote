import AppKit

/// The editor's text view: a TextKit 2 text view that edits the note's source, with its markup hidden. Its controller sends
/// every change on to Intertext.
///
/// Return continues lists; Shift-Return inserts a plain newline instead of AppKit's line separator (U+2028), which would
/// otherwise end up in the note's file. Undo and redo use the controller's undo manager for the open note.
@MainActor
internal final class NoteTextView: MarkupTextView {
    internal weak var editor: NoteEditorController?

    /// A no-break space typed in list markup, as Option-Space after Option-6 for `]` on German keyboards, is a space.
    override internal func insertText(_ string: Any, replacementRange: NSRange) {
        guard (string as? String) == ListMarkup.noBreakSpace, self.isCaretInListMarkup(replacementRange) == true else {
            super.insertText(string, replacementRange: replacementRange)
            return
        }
        super.insertText(" ", replacementRange: replacementRange)
    }

    /// Whether the text from the start of the caret's line to the insertion point is list markup.
    private func isCaretInListMarkup(_ replacementRange: NSRange) -> Bool {
        let location = replacementRange.location == NSNotFound ? self.selectedRange().location : replacementRange.location
        let string = self.string as NSString
        let line = string.paragraphRange(for: NSRange(location: location, length: 0))
        return ListMarkup.isMarkup(string.substring(with: NSRange(location: line.location, length: location - line.location)))
    }

    override internal func insertNewline(_ sender: Any?) {
        if self.insertHeadingAfterFold() == false, self.editor?.continueList() != true {
            super.insertNewline(sender)
        }
    }

    override internal func insertLineBreak(_ sender: Any?) {
        self.insertText("\n", replacementRange: self.selectedRange())
    }

    /// The undo manager would also change a text that can't be edited.
    @objc internal func undo(_ sender: Any?) {
        if self.isEditable == true {
            self.undoManager?.undo()
        }
    }

    @objc internal func redo(_ sender: Any?) {
        if self.isEditable == true {
            self.undoManager?.redo()
        }
    }

    override internal func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        switch item.action {
            case #selector(self.undo(_:)):
                return self.isEditable == true && self.undoManager?.canUndo == true
            case #selector(self.redo(_:)):
                return self.isEditable == true && self.undoManager?.canRedo == true
            default:
                return super.validateUserInterfaceItem(item)
        }
    }
}
