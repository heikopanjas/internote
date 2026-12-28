import AppKit
import Testing

@testable import Internote

/// The title above the text in the editor, with real key events in a window.
@MainActor
struct EditorTitleTests {
    static let drawer = ":PROPERTIES:\n:ID:       x\n:END:\n"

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
        self.window.isReleasedWhenClosed = false
        self.window.contentViewController = self.editor
        self.editor.suggestions = { MentionSuggestions(contexts: ["Büro"]) }
    }

    var title: NSTextView {
        return self.editor.titleView.textView
    }

    /// Opens a note with the focus in its title.
    func open(_ source: String) async throws -> URL {
        let url = try self.notes.write("a.org", source)
        await self.library.scan()
        await self.editor.show(url).value
        self.window.setContentSize(NSSize(width: 600, height: 400))
        self.window.layoutIfNeeded()
        self.window.makeFirstResponder(self.title)
        return url
    }

    func press(_ characters: String, code: UInt16 = 0) async throws {
        let event = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: self.window.windowNumber, context: nil,
                characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code))
        self.window.firstResponder?.keyDown(with: event)
        await self.editor.titleView.mentionPicker.loadTask?.value
        await self.editor.titleView.mentionPicker.takeTask?.value
    }

    func type(_ text: String) async throws {
        for character in text {
            try await self.press(String(character))
        }
    }

    func source(_ url: URL) -> String {
        return self.library.live.session.documents[url]?.text.string ?? ""
    }

    @Test func typingChangesTheTitleLineAndReturnGoesToTheText() async throws {
        var changes = 0
        self.editor.onTitleChange()
        self.editor.onTitleChange = { changes += 1 }
        let url = try await self.open(Self.drawer + "#+TITLE: Einkauf\n\nMilch\n")
        #expect(self.title.string == "Einkauf")
        #expect(self.editor.header.isHidden == false)
        #expect(self.editor.noteUndoManager.canUndo == false)
        self.title.setSelectedRange(NSRange(location: 7, length: 0))
        try await self.type(" ab")
        #expect(self.source(url) == Self.drawer + "#+TITLE: Einkauf ab\n\nMilch\n")
        #expect(self.editor.noteTitle == "Einkauf ab")
        #expect(self.editor.revision == self.library.live.session.documents[url]?.revision)
        // The space alone isn't part of the title yet.
        #expect(changes == 2)
        try await self.press("\r", code: 36)
        #expect(self.window.firstResponder === self.editor.textView)
        try await self.type("x")
        #expect(self.source(url) == Self.drawer + "#+TITLE: Einkauf ab\n\nxMilch\n")
        // Title and text share the note's undo history.
        while self.editor.noteUndoManager.canUndo == true {
            self.editor.noteUndoManager.undo()
        }
        #expect(self.source(url) == Self.drawer + "#+TITLE: Einkauf\n\nMilch\n")
        #expect(self.title.string == "Einkauf")
        while self.editor.noteUndoManager.canRedo == true {
            self.editor.noteUndoManager.redo()
        }
        #expect(self.source(url) == Self.drawer + "#+TITLE: Einkauf ab\n\nxMilch\n")
        await self.editor.show(nil).value
        #expect(try self.notes.read("a.org") == Self.drawer + "#+TITLE: Einkauf ab\n\nxMilch\n")
        #expect(self.editor.header.isHidden == true)
        self.window.orderOut(nil)
    }

    @Test func namesInTheTitleJoinTheFileTags() async throws {
        let url = try await self.open(Self.drawer + "Milch\n")
        #expect(self.title.string == "")
        #expect(self.editor.noteTitle == "Milch")
        try await self.type("Laden @")
        try await self.press("\r", code: 36)
        #expect(self.window.firstResponder === self.title)
        #expect(self.source(url) == Self.drawer + "#+TITLE: Laden\n#+FILETAGS: :@Büro:\nMilch\n")
        #expect(self.editor.mentionBar.mentions.map(\.mention.name) == ["Büro"])
        #expect(self.editor.textView.string == "Milch\n")
        let done = self.source(url)
        while self.editor.noteUndoManager.canUndo == true {
            self.editor.noteUndoManager.undo()
        }
        #expect(self.title.string == "")
        #expect(self.source(url) == Self.drawer + "#+TITLE:\nMilch\n")
        while self.editor.noteUndoManager.canRedo == true {
            self.editor.noteUndoManager.redo()
        }
        #expect(self.title.string == "Laden ")
        #expect(self.source(url) == done)
        self.window.orderOut(nil)
    }

    /// Changes in the header leave the text's styling alone, which must then be the same as after styling everything, and later
    /// edits must still land where they were typed.
    @Test func headerChangesKeepTheTextInStep() async throws {
        let url = try await self.open("Milch *fett* und @wort\n\n- [ ] Eier\n")
        let same = { () -> Bool in
            let text = NSAttributedString(attributedString: self.editor.textView.attributedString())
            // The same settings again would style nothing.
            self.editor.apply(TypographySettings(textSize: .large))
            self.editor.apply(.standard)
            return text.looksLike(self.editor.textView.attributedString())
        }
        try await self.type("Einkauf")
        #expect(same() == true)
        self.editor.set(Mention(kind: .tag, name: "neu"), isOn: true)
        #expect(self.editor.bodyStart == NoteHeader.end(of: self.source(url)))
        #expect(same() == true)
        self.editor.set(Mention(kind: .tag, name: "neu"), isOn: false)
        self.window.makeFirstResponder(self.editor.textView)
        self.editor.textView.setSelectedRange(NSRange(location: 5, length: 0))
        try await self.type("x")
        #expect(self.source(url).hasSuffix("#+TITLE: Einkauf\nMilchx *fett* und @wort\n\n- [ ] Eier\n") == true)
        #expect(same() == true)
        // A change from elsewhere the text doesn't show yet comes along.
        let end = self.source(url).utf8.count
        _ = self.library.replace(end ..< end, with: "- [ ] Brot\n", in: url)
        self.window.makeFirstResponder(self.title)
        try await self.type("!")
        #expect(self.editor.textView.string == "Milchx *fett* und @wort\n\n- [ ] Eier\n- [ ] Brot\n")
        #expect(self.source(url).contains("#+TITLE: Einkauf!\n") == true)
        self.window.orderOut(nil)
    }

    @Test func theTitleFollowsTheNoteAndTheSourceHidesIt() async throws {
        let url = try await self.open(Self.drawer + "#+TITLE: Alt\n\nMilch\n")
        #expect(self.library.setTitle("Neu", in: url).isEmpty == false)
        #expect(self.library.setTitle("Neu", in: url).isEmpty == true)
        self.editor.followSource()
        #expect(self.title.string == "Neu")
        self.editor.toggleSource()
        #expect(self.editor.header.isHidden == true)
        #expect(self.window.firstResponder === self.editor.textView)
        let place = (self.editor.textView.string as NSString).range(of: "Neu")
        self.editor.textView.insertText("Anders", replacementRange: place)
        // Undoing in the source doesn't bring the hidden title back.
        self.editor.noteUndoManager.undo()
        #expect(self.source(url) == Self.drawer + "#+TITLE: Neu\n\nMilch\n")
        self.editor.noteUndoManager.redo()
        #expect(self.source(url) == Self.drawer + "#+TITLE: Anders\n\nMilch\n")
        self.editor.toggleSource()
        #expect(self.editor.header.isHidden == false)
        #expect(self.title.string == "Anders")
        #expect(self.editor.noteUndoManager.canUndo == false)
        #expect(self.editor.textView(self.editor.textView, doCommandBy: #selector(NSResponder.insertBacktab(_:))) == true)
        #expect(self.window.firstResponder === self.title)
        // Nothing to change without a note.
        await self.editor.show(nil).value
        self.editor.titleView.onChange("x")
        #expect(self.library.setTitle("x", in: url).isEmpty == true)
        self.window.orderOut(nil)
    }

    // MARK: - Tables

    /// A table shows drawn, and working beside it leaves its source alone.
    @Test func aTableAtTheTopIsSelectedAndLeftUpwards() async throws {
        let table = "| a | b |\n|---+---|\n| 1 | 2 |\n"
        let url = try await self.open(Self.drawer + "#+TITLE: T\n\n" + table + "Text\n")
        let text = self.editor.textView
        self.window.makeFirstResponder(text)
        text.setSelectedRange(NSRange(location: (table as NSString).length, length: 0))
        text.doCommand(by: #selector(NSResponder.moveUp(_:)))
        #expect(text.selectedTable == NSRange(location: 0, length: (table as NSString).length))
        text.doCommand(by: #selector(NSResponder.moveUp(_:)))
        #expect(self.window.firstResponder === self.title)
        #expect(self.source(url) == Self.drawer + "#+TITLE: T\n\n" + table + "Text\n")
        self.window.makeFirstResponder(text)
        text.setSelectedRange(NSRange(location: 0, length: 0))
        text.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        text.insertText("neu", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(self.source(url).hasSuffix("\n\n\(table)neu\nText\n") == true)
        // The source shows it as it is written.
        self.editor.toggleSource()
        #expect(text.textStorage?.attribute(NoteStyler.tableAttribute, at: text.selectedRange().location - 8, effectiveRange: nil) == nil)
    }

    /// A change from elsewhere, such as from Emacs, in one row draws the whole table anew.
    @Test func aTableFollowsItsSource() async throws {
        self.library.onEvent = self.editor.handle
        let url = try await self.open("Text\n| a |\n| b |\n")
        let storage = try #require(self.editor.textView.textStorage)
        let old = storage.attribute(NoteStyler.tableAttribute, at: 6, effectiveRange: nil) as? DrawnTable
        try self.notes.write("a.org", "Text\n| a |\n| lang |\n")
        await self.library.scan()
        #expect(await waitUntil { self.editor.textView.string.contains("lang") } == true)
        let new = storage.attribute(NoteStyler.tableAttribute, at: 6, effectiveRange: nil) as? DrawnTable
        #expect(new != nil)
        #expect(new !== old)
        #expect(storage.attribute(NoteStyler.tableAttribute, at: 13, effectiveRange: nil) as? DrawnTable === new)
        #expect(self.source(url).contains("lang") == true)
    }
}
