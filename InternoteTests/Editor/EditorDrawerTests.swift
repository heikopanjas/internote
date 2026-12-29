import AppKit
import Testing

@testable import Internote

/// Editing beside the drawers below headings, which don't show. `§` stands for a drawer in these texts, and `^` for the caret or both ends of a selection.
@MainActor
struct EditorDrawerTests {
    static let drawer = ":PROPERTIES:\n:ID: x\n:END:\n"

    let base: EditorFoldTests
    var textView: NoteTextView {
        return self.base.textView
    }

    init() throws {
        self.base = try EditorFoldTests()
    }

    static func source(_ text: String) -> String {
        return text.replacingOccurrences(of: "§", with: Self.drawer)
    }

    @discardableResult
    func open(_ marked: String) async throws -> URL {
        let parts = marked.components(separatedBy: "^").map(Self.source)
        let url = try await self.base.open(parts.joined())
        let start = (parts[0] as NSString).length
        self.textView.setSelectedRange(NSRange(location: start, length: parts.count > 2 ? (parts[1] as NSString).length : 0))
        return url
    }

    /// The text with `§` for each drawer that doesn't show, and the caret.
    var state: String {
        let text = NSMutableString(string: self.textView.string)
        text.insert("^", at: self.textView.selectedRange().upperBound)
        if self.textView.selectedRange().length > 0 {
            text.insert("^", at: self.textView.selectedRange().location)
        }
        return text.replacingOccurrences(of: Self.drawer, with: "§")
    }

    @Test func drawersDoNotShowInTheNote() async throws {
        defer { self.base.close() }
        let source = Self.source("* A\n§a\n* B\n§* C\n§\nc\n")
        let url = try await self.base.open(source)
        #expect(self.base.shown == "* A|a|* B|* C||c")
        // The source has them, and coming back hides them again.
        self.base.base.editor.toggleSource()
        #expect(self.base.shown.contains(":PROPERTIES:|:ID: x|:END:") == true)
        self.base.base.editor.toggleSource()
        #expect(self.base.shown == "* A|a|* B|* C||c")
        await self.base.base.library.saveAll()
        #expect(try String(contentsOf: url, encoding: .utf8) == EditorKeyEventTests.header + source)
    }

    @Test(arguments: [
        ("* A^\n§b\n", #selector(NSResponder.moveRight(_:)), "* A\n§^b\n"), ("* A\n§^b\n", #selector(NSResponder.moveLeft(_:)), "* A^\n§b\n"),
        ("* A^\n§b\n", #selector(NSResponder.moveDown(_:)), "* A\n§b^\n"), ("* A\n§b^\n", #selector(NSResponder.moveUp(_:)), "* A^\n§b\n"),
        ("* ^A\n§", #selector(NSResponder.moveToEndOfDocument(_:)), "* A^\n§"), ("* A^\n§b\n", #selector(NSResponder.moveRightAndModifySelection(_:)), "* A^\n§^b\n")
    ])
    func theCaretGoesPastADrawer(before: String, command: Selector, after: String) async throws {
        defer { self.base.close() }
        try await self.open(before)
        self.textView.doCommand(by: command)
        #expect(self.state == after)
    }

    @Test(arguments: [
        // Return at the end of the heading, in it, and at its start.
        ("* A^\n§b\n", "* A\n§^\nb\n"), ("* A^\n§", "* A\n§^\n"), ("* Ab^cd\n§e\n", "* Ab\n§^cd\ne\n"), ("* ^A\n§b\n", "\n* ^A\n§b\n"),
        ("* A\nSCHEDULED: <2026-12-29>^\n§b\n", "* A\nSCHEDULED: <2026-12-29>\n§^\nb\n"), ("* A^\nSCHEDULED: <2026-12-29>\n§b\n", "* A\nSCHEDULED: <2026-12-29>\n§^\nb\n"),
        ("* A\n§b^\n", "* A\n§b\n^\n"), ("* ^A\nb\n", "\n* ^A\nb\n")
    ])
    func returnGoesOnBelowTheDrawer(before: String, after: String) async throws {
        defer { self.base.close() }
        try await self.open(before)
        try self.base.base.press("\r", code: 36)
        #expect(self.state == after)
    }

    @Test(arguments: [
        ("* A\n§^b\nc\n", #selector(NSResponder.deleteBackward(_:)), "* A^b\n§c\n"), ("* A^\n§b\nc\n", #selector(NSResponder.deleteForward(_:)), "* A^b\n§c\n"),
        ("* A\n§^\nc\n", #selector(NSResponder.deleteBackward(_:)), "* A^\n§c\n"),
        // Of the heading's text something is left, or nothing.
        ("* A^bc\n§d^e\n", #selector(NSResponder.deleteBackward(_:)), "* A^e\n§"), ("* ^Abc\n§d^e\n", #selector(NSResponder.deleteBackward(_:)), "^e\n"),
        ("a\n* ^Abc^\n§d\n", #selector(NSResponder.deleteBackward(_:)), "a\n* ^\n§d\n"), ("* A^bc^\n§d\n", #selector(NSResponder.deleteBackward(_:)), "* A^\n§d\n"),
        ("* A\n§b ^cd\n", #selector(NSResponder.deleteWordBackward(_:)), "* A\n§^cd\n"), ("* A\n§b^\n* B\n§c\n", #selector(NSResponder.deleteBackward(_:)), "* A\n§^\n* B\n§c\n"),
        ("* A\n§b^\n* C\n§c\n", #selector(NSResponder.deleteForward(_:)), "* A\n§b^C\n§c\n"), ("a^b\n* C\n§c^d\n", #selector(NSResponder.deleteBackward(_:)), "a^d\n"),
        // Without its heading the planning line goes too.
        ("a\n^* C\n^CLOSED: x\n§d\n", #selector(NSResponder.deleteBackward(_:)), "a\n^\nd\n")
    ])
    func deletingKeepsADrawerWithItsHeading(before: String, command: Selector, after: String) async throws {
        defer { self.base.close() }
        try await self.open(before)
        self.textView.doCommand(by: command)
        #expect(self.state == after)
    }

    /// Without its heading a drawer is text again.
    @Test func adrawerWithoutAHeadingShows() async throws {
        defer { self.base.close() }
        try await self.open("* ^A\n§b\n")
        self.textView.doCommand(by: #selector(NSResponder.deleteBackward(_:)))
        #expect(self.base.shown == "A|:PROPERTIES:|:ID: x|:END:|b")
        self.base.base.editor.noteUndoManager.undo()
        #expect(self.base.shown == "* A|b")
    }

    @Test func typingBesideADrawerIsOrdinary() async throws {
        defer { self.base.close() }
        let url = try await self.open("* A^\n§b\n")
        self.textView.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(self.state == "* Ax^\n§b\n")
        self.textView.setSelectedRange(NSRange(location: 3, length: 1))
        self.textView.insertText("y\nz", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(self.state == "* Ay\n§z^\nb\n")
        // Over the drawer, also with a dead key.
        self.textView.selectAll(nil)
        #expect(self.textView.selectedRange().length == (self.textView.string as NSString).length)
        try self.base.place("Ay^")
        self.textView.setSelectedRange(NSRange(location: 3, length: (Self.source("y\n§z") as NSString).length))
        self.textView.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        self.textView.insertText("é", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(self.state == "* Aé^\n§b\n")
        await self.base.base.library.saveAll()
        #expect(try String(contentsOf: url, encoding: .utf8).hasSuffix(Self.source("* Aé\n§b\n")) == true)
    }

    /// Moving, folding, and changing levels take it along.
    @Test func aDrawerGoesWithItsHeading() async throws {
        defer { self.base.close() }
        try await self.open("* A^\n§a\n* B\nb\n")
        #expect(self.textView.moveEntry(.down) == true)
        #expect(self.state == "* B\nb\n* A^\n§a\n")
        #expect(self.base.shown == "* B|b|* A|a")
        #expect(self.textView.moveEntry(.right) == true)
        #expect(self.base.shown == "* B|b|** A|a")
        #expect(self.textView.toggleFold(wholeSection: false) == true)
        #expect(self.base.shown == "* B|b|** A…")
        self.textView.doCommand(by: #selector(NSResponder.moveRight(_:)))
        #expect(self.state == "* B\nb\n** A^\n§a\n")
        #expect(self.textView.toggleFold(wholeSection: false) == true)
        #expect(self.base.shown == "* B|b|** A|a")
    }

    /// A copy would have the ID of its original, which a link couldn't tell apart; what was cut has it alone.
    @Test func aPastedCopyHasNoID() async throws {
        defer { self.base.close() }
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("InternoteDrawerTests"))
        defer { pasteboard.releaseGlobally() }
        try await self.open("^* A\n§a\n^b\n")
        let type = NSPasteboard.PasteboardType.string
        pasteboard.declareTypes([type], owner: nil)
        #expect(self.textView.writeSelection(to: pasteboard, type: type) == true)
        #expect(pasteboard.string(forType: type) == Self.source("* A\n§a\n"))
        self.textView.setSelectedRange(NSRange(location: (self.textView.string as NSString).length, length: 0))
        #expect(self.textView.readSelection(from: pasteboard, type: type) == true)
        #expect(self.state == "* A\n§a\nb\n* A\na\n^")
        // Cut, and pasted again.
        self.textView.setSelectedRange(NSRange(location: 0, length: (Self.source("* A\n§a\n") as NSString).length))
        self.textView.delete(nil)
        #expect(self.state == "^b\n* A\na\n")
        #expect(self.textView.readSelection(from: pasteboard, type: type) == true)
        #expect(self.state == "* A\n§a\n^b\n* A\na\n")
        // The source takes text as it is.
        self.base.base.editor.toggleSource()
        self.textView.setSelectedRange(NSRange(location: (self.textView.string as NSString).length, length: 0))
        #expect(self.textView.readSelection(from: pasteboard, type: type) == true)
        #expect(self.textView.string.components(separatedBy: ":ID: x").count == 3)
    }

    /// A look at the source, to see the drawer, doesn't cost the steps to undo.
    @Test func undoOutlastsALookAtTheSource() async throws {
        defer { self.base.close() }
        let editor = self.base.base.editor
        let typed = { (text: String) in self.textView.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0)) }
        try await self.open("* A\n§a^\n")
        typed("b")
        editor.toggleSource()
        #expect(editor.noteUndoManager.canUndo == false)
        editor.toggleSource()
        self.textView.undo(nil)
        #expect(self.state.replacingOccurrences(of: "^", with: "") == "* A\n§a\n")
        self.textView.redo(nil)
        #expect(self.state.replacingOccurrences(of: "^", with: "") == "* A\n§ab\n")
        // After a change in the source the note's steps don't fit anymore, but the source keeps its own.
        editor.toggleSource()
        self.textView.setSelectedRange(NSRange(location: (self.textView.string as NSString).length, length: 0))
        typed("c")
        editor.toggleSource()
        #expect(editor.noteUndoManager.canUndo == false)
        #expect(self.textView.string.hasSuffix("ab\nc") == true)
        editor.toggleSource()
        self.textView.undo(nil)
        #expect(self.textView.string.hasSuffix("ab\n") == true)
        // Another note has nothing to do with any of it.
        await editor.show(nil).value
        #expect(editor.noteUndoManager.canUndo == false)
    }

    /// The link field opens at the caret, also on the empty last line.
    @Test func theCaretHasAPlaceOnTheScreen() async throws {
        defer { self.base.close() }
        try await self.open("A\n§^")
        // In a window too small for any text there is no caret to find.
        #expect(try #require(self.textView.caretOnScreen).height == 20)
        self.base.base.window.setContentSize(NSSize(width: 600, height: 400))
        self.base.base.window.layoutIfNeeded()
        let caret = try #require(self.textView.caretOnScreen)
        #expect(caret.height > 10)
        #expect(caret.height < 20)
        #expect(self.base.base.window.frame.contains(caret.origin) == true)
    }

    /// The space above and below a heading is the same with a drawer and without.
    @Test func aDrawerTakesNoSpace() async throws {
        defer { self.base.close() }
        var heights: [[CGFloat]] = []
        for source in ["a\n\n* A\n§\nb\n* B\n§* C\n§c\n", "a\n\n* A\n\nb\n* B\n* C\nc\n"] {
            try await self.open(source)
            var frames: [CGFloat] = []
            let manager = try #require(self.textView.textLayoutManager)
            manager.enumerateTextLayoutFragments(from: manager.documentRange.location, options: [.ensuresLayout]) { fragment in
                frames.append(fragment.layoutFragmentFrame.height)
                return true
            }
            heights.append(frames)
            await self.base.base.editor.show(nil).value
        }
        #expect(heights[0] == heights[1])
    }

    /// In a long note with a hundred drawers. Letters in a heading take longer in Intertext, with and without drawers.
    @Test func typingStaysFast() async throws {
        defer { self.base.close() }
        let section = "* Kapitel\n§" + String(repeating: "Ein Satz mit ein paar Worten darin.\n\n", count: 28)
        try await self.open(String(repeating: section, count: 100))
        #expect(self.textView.drawers.drawers.count == 100)
        try self.base.place("Worten^")
        let clock = ContinuousClock()
        let typing = (0 ..< 5).map { _ in clock.measure { self.textView.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0)) } }
        let text = NSMutableString(string: self.textView.string)
        let reading = (0 ..< 5).map { _ in clock.measure { _ = HeadingDrawers(in: text) } }
        // 4 ms and 1 ms on the maintainer's Mac, with room for a slow CI runner.
        #expect((typing.min() ?? .seconds(1)) < .milliseconds(80))
        #expect((reading.min() ?? .seconds(1)) < .milliseconds(20))
    }
}
