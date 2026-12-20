import AppKit
import Testing

@testable import Internote

@MainActor
struct NoteTextViewTests {
    /// No test sends mouse events to a text view: `NSTextView.mouseDown` runs a tracking loop that waits for a mouse-up.
    @Test func newlinesArePlainAndUndoNeedsAManager() throws {
        let guardian = TextKit1Guard()
        let view = NoteTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
        #expect(view.textLayoutManager != nil)
        view.insertText("a", replacementRange: NSRange(location: NSNotFound, length: 0))
        view.insertNewline(nil)
        view.insertLineBreak(nil)
        #expect(view.string == "a\n\n")
        let undo = NSMenuItem(title: "Undo", action: #selector(NoteTextView.undo(_:)), keyEquivalent: "")
        let redo = NSMenuItem(title: "Redo", action: #selector(NoteTextView.redo(_:)), keyEquivalent: "")
        #expect(view.validateUserInterfaceItem(undo) == false)
        #expect(view.validateUserInterfaceItem(redo) == false)
        view.undo(nil)
        view.redo(nil)
        _ = view.validateUserInterfaceItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: ""))
        #expect(guardian.fallbackCount == 0)
    }

    @Test func noBreakSpacesTypedInListMarkupAreSpaces() {
        let view = NoteTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
        let none = NSRange(location: NSNotFound, length: 0)
        view.insertText("- [ ]", replacementRange: none)
        view.insertText("\u{00A0}", replacementRange: none)
        view.insertText("2", replacementRange: none)
        view.insertText("\u{00A0}", replacementRange: none)
        view.insertText("kg", replacementRange: none)
        #expect(view.string == "- [ ] 2\u{00A0}kg")
        view.insertText("\u{00A0}", replacementRange: NSRange(location: 1, length: 1))
        #expect(view.string.hasPrefix("- [ ]") == true)
    }
}
