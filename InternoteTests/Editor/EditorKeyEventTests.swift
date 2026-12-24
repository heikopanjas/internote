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

    @Test func theSignOffersContextsAndReturnChoosesOne() async throws {
        let url = try await self.open("#+TITLE: Notiz @anna. Rest\n\nMilch\n")
        defer { self.window.orderOut(nil) }
        #expect(self.editor.noteTitle == "Notiz. Rest")
        // The list closes when its sign is out of view, so the text needs a size.
        self.window.setContentSize(NSSize(width: 600, height: 400))
        self.window.layoutIfNeeded()
        self.editor.mentionPicker.suggestions = { MentionSuggestions(contexts: ["Büro", "Home"]) }
        self.editor.textView.setSelectedRange(NSRange(location: 5, length: 0))
        try self.press(" ", code: 49)
        try self.press("@", code: 37, modifiers: .option)
        await self.editor.mentionPicker.loadTask?.value
        #expect(self.editor.mentionPicker.rows == [.existing("Büro"), .existing("Home")])
        try self.press("\u{F701}", code: 125)
        try self.press("\r", code: 36)
        #expect(self.shown == "Milch @Home \n")
        #expect(self.session(url).hasSuffix("Milch @Home \n") == true)
        #expect(self.editor.textView.textStorage?.attribute(.foregroundColor, at: 6, effectiveRange: nil) as? NSColor == .controlAccentColor)
        // The source has no picker, and switching to it closes an open one.
        try self.press("#", code: 42)
        #expect(self.editor.mentionPicker.mention != nil)
        self.editor.toggleSource()
        #expect(self.editor.mentionPicker.mention == nil)
        try self.press(" ", code: 49)
        try self.press("@", code: 37, modifiers: .option)
        #expect(self.editor.mentionPicker.mention == nil)
        self.editor.toggleSource()
        try self.press(" ", code: 49)
        try self.press("#", code: 42)
        #expect(self.editor.mentionPicker.mention != nil)
        self.window.makeFirstResponder(nil)
        #expect(self.editor.mentionPicker.mention == nil)
    }
}
