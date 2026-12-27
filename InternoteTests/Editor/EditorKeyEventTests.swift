import AppKit
import Testing

@testable import Internote

/// Real key events in a window, through the input context, as the keyboard sends them.
@MainActor
struct EditorKeyEventTests {
    static let header = "#+TITLE: Notiz\n\n"

    let notes: NoteFolder
    let recovery: TemporaryFolder
    let library: NotesLibrary
    let editor = NoteEditorController()
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.titled], backing: .buffered, defer: false)

    init() throws {
        self.notes = try NoteFolder()
        self.recovery = try TemporaryFolder()
        self.library = NotesLibrary(folder: self.notes.url, configuration: .testing(recovery: self.recovery.url))
        self.editor.library = self.library
        // Closing a window AppKit releases itself would over-release this one.
        self.window.isReleasedWhenClosed = false
        self.window.contentViewController = self.editor
    }

    func open(_ source: String) async throws -> URL {
        let url = try self.notes.write("a.org", source)
        await self.library.scan()
        await self.editor.show(url).value
        self.window.makeFirstResponder(self.editor.textView)
        return url
    }

    func press(_ characters: String, code: UInt16, modifiers: NSEvent.ModifierFlags = []) throws {
        let event = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: self.window.windowNumber, context: nil,
                characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code))
        self.editor.textView.keyDown(with: event)
    }

    func session(_ url: URL) -> String {
        return self.library.live.session.documents[url]?.text.string ?? ""
    }

    var shown: String {
        return self.editor.textView.string
    }

    @Test func typingReturnBackspaceAndUndoWorkFromTheKeyboard() async throws {
        let url = try await self.open(Self.header + "Ein Absatz\n- [ ] Milch\n")
        let end = (self.shown as NSString).range(of: "Milch").upperBound
        self.editor.textView.setSelectedRange(NSRange(location: end, length: 0))
        try self.press("x", code: 7)
        try self.press("\r", code: 36)
        try self.press("y", code: 16)
        #expect(self.session(url).hasSuffix("- [ ] Milchx\n- [ ] y\n") == true)
        #expect(self.shown.hasSuffix("- [ ] Milchx\n- [ ] y\n") == true)
        try self.press("\u{7F}", code: 51)
        #expect(self.session(url).hasSuffix("- [ ] Milchx\n- [ ] \n") == true)
        let undo = NSMenuItem(title: "Undo", action: #selector(NoteTextView.undo(_:)), keyEquivalent: "z")
        #expect(self.editor.textView.validateUserInterfaceItem(undo) == true)
        while self.editor.noteUndoManager.canUndo == true {
            self.editor.textView.undo(nil)
        }
        #expect(self.shown == "Ein Absatz\n- [ ] Milch\n")
        #expect(self.session(url).hasSuffix(Self.header + "Ein Absatz\n- [ ] Milch\n") == true)
        self.window.orderOut(nil)
    }

    @Test func returnAtTheStartOfALineAndManyTimesInARow() async throws {
        let url = try await self.open(Self.header + "Eins\nZwei\n")
        self.editor.textView.setSelectedRange(NSRange(location: 5, length: 0))
        try self.press("\r", code: 36)
        try self.press("\r", code: 36)
        try self.press("\r", code: 36)
        #expect(self.shown == "Eins\n\n\n\nZwei\n")
        #expect(self.editor.textView.selectedRange() == NSRange(location: 8, length: 0))
        try self.press("a", code: 0)
        #expect(self.session(url).hasSuffix("Eins\n\n\n\naZwei\n") == true)
        self.window.orderOut(nil)
    }

    @Test func deadKeysCompose() async throws {
        let url = try await self.open(Self.header + "Eins\n")
        self.editor.textView.setSelectedRange(NSRange(location: 4, length: 0))
        try self.press("\r", code: 36)
        self.editor.textView.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        self.editor.textView.insertText("é", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(self.shown == "Eins\né\n")
        #expect(self.session(url).hasSuffix("Eins\né\n") == true)
        self.window.orderOut(nil)
    }

    func pressOptionArrow(up: Bool) throws {
        try self.press(up == true ? "\u{F700}" : "\u{F701}", code: up == true ? 126 : 125, modifiers: [.option, .function, .numericPad])
    }

    @Test func optionArrowsMoveHeadingsAndListItems() async throws {
        let body = "* Eins\ntext\n\n* Zwei\n1. a\n2. b"
        let url = try await self.open(Self.header + body)
        let textView = self.editor.textView
        let caret = (self.shown as NSString).range(of: "Eins").upperBound
        textView.setSelectedRange(NSRange(location: caret, length: 0))
        try self.pressOptionArrow(up: true)
        #expect(self.shown == body)
        // AppKit makes one undo group per event; without its event loop, the test makes them.
        let undoManager = self.editor.noteUndoManager
        undoManager.groupsByEvent = false
        undoManager.beginUndoGrouping()
        try self.pressOptionArrow(up: false)
        let moved = "* Zwei\n1. a\n2. b\n\n* Eins\ntext"
        #expect(self.shown == moved)
        #expect(self.session(url).hasSuffix(Self.header + moved) == true)
        #expect(textView.selectedRange() == NSRange(location: (moved as NSString).range(of: "Eins").upperBound, length: 0))
        undoManager.endUndoGrouping()
        undoManager.beginUndoGrouping()
        try self.pressOptionArrow(up: true)
        undoManager.endUndoGrouping()
        #expect(self.shown == body)
        #expect(textView.selectedRange().location == caret)
        // Each move is one step to undo.
        textView.undo(nil)
        #expect(self.shown == moved)
        textView.undo(nil)
        #expect(self.shown == body)
        #expect(self.session(url).hasSuffix(Self.header + body) == true)
        undoManager.groupsByEvent = true
        textView.setSelectedRange((body as NSString).range(of: "b", options: .backwards))
        try self.pressOptionArrow(up: true)
        #expect(self.shown == "* Eins\ntext\n\n* Zwei\n1. b\n2. a")
        #expect(textView.selectedRange() == ("* Eins\ntext\n\n* Zwei\n1. b" as NSString).range(of: "b"))
        self.window.orderOut(nil)
    }

    @Test func elsewhereOptionArrowsMoveByParagraph() async throws {
        _ = try await self.open(Self.header + "* Eins\nEin Absatz\n* Zwei\n")
        let textView = self.editor.textView
        let paragraph = (self.shown as NSString).range(of: "Ein Absatz")
        textView.setSelectedRange(NSRange(location: paragraph.location + 4, length: 0))
        try self.pressOptionArrow(up: true)
        #expect(textView.selectedRange() == NSRange(location: paragraph.location, length: 0))
        try self.pressOptionArrow(up: false)
        #expect(textView.selectedRange() == NSRange(location: paragraph.upperBound, length: 0))
        #expect(self.shown == "* Eins\nEin Absatz\n* Zwei\n")
        // Nor does an arrow without Option move anything, or one in a text that can't be edited or in the title.
        textView.setSelectedRange(NSRange(location: 4, length: 0))
        try self.press("\u{F701}", code: 125, modifiers: [.function, .numericPad])
        textView.setSelectedRange(NSRange(location: 4, length: 0))
        textView.isEditable = false
        #expect(textView.moveEntry(.down) == false)
        textView.isEditable = true
        self.editor.titleView.textView.string = "- a\n- b"
        #expect(self.editor.titleView.textView.moveEntry(.down) == false)
        #expect(self.shown == "* Eins\nEin Absatz\n* Zwei\n")
        self.window.orderOut(nil)
    }

    @Test func optionArrowsToTheSidesChangeTheLevel() async throws {
        let body = "* Eins\n** Zwei\n1. a\n2. b\n3. c\nEin Absatz\n"
        let url = try await self.open(Self.header + body)
        let textView = self.editor.textView
        func press(right: Bool) throws {
            try self.press(right == true ? "\u{F703}" : "\u{F702}", code: right == true ? 124 : 123, modifiers: [.option, .function, .numericPad])
        }
        textView.setSelectedRange(NSRange(location: 4, length: 0))
        try press(right: false)
        #expect(self.shown == body)
        try press(right: true)
        #expect(self.shown == "** Eins\n*** Zwei\n1. a\n2. b\n3. c\nEin Absatz\n")
        #expect(textView.selectedRange() == NSRange(location: 5, length: 0))
        try press(right: false)
        #expect(self.shown == body)
        #expect(textView.selectedRange() == NSRange(location: 4, length: 0))
        textView.setSelectedRange((body as NSString).range(of: "b"))
        try press(right: true)
        let changed = "* Eins\n** Zwei\n1. a\n   1. b\n2. c\nEin Absatz\n"
        #expect(self.shown == changed)
        #expect(self.session(url).hasSuffix(Self.header + changed) == true)
        #expect(textView.selectedRange() == (changed as NSString).range(of: "b"))
        // In ordinary text the caret moves by a word.
        let paragraph = (changed as NSString).range(of: "Ein Absatz")
        textView.setSelectedRange(NSRange(location: paragraph.upperBound, length: 0))
        try press(right: false)
        #expect(self.shown == changed)
        #expect(textView.selectedRange() == NSRange(location: paragraph.location + 4, length: 0))
        self.window.orderOut(nil)
    }
}
